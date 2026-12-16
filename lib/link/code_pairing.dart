// Pairing by a short code. The instructor tablet shows a 6-digit code, the
// device types it. The two exchange their WebRTC connection details through
// a public relay (PeerJS cloud) once; after that the data goes directly
// between the iPads over Wi-Fi and the relay is closed. So internet is
// needed only while pairing.

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../app_version.dart';
import '../engine/link_protocol.dart';
import 'link_transport.dart';
import 'peer_connector.dart';
import 'signal_codec.dart';

/// One message from the relay.
@immutable
class RelayMessage {
  const RelayMessage(this.type, {this.src, this.payload});

  /// OFFER, ANSWER, EXPIRE (the other side never picked the message up),
  /// or [closed] when the connection to the relay itself dropped.
  final String type;

  /// Local marker type: the relay connection was lost after it was open.
  static const closed = 'CLOSED';
  final String? src;
  final String? payload;
}

class RelayIdTaken implements Exception {}

/// A connection to the relay under a chosen id.
abstract class RelayChannel {
  /// Connects as [id]. Throws [RelayIdTaken] when the id is in use, or
  /// another error when the relay cannot be reached.
  Future<void> open(String id);

  Stream<RelayMessage> get messages;

  void send(String dst, String type, String payload);

  Future<void> close();
}

/// Relay ids of this app, versioned so other PeerJS users never collide.
String instructorRelayId(String code) => 'resqsim-v1-$code';

enum CodeStep {
  /// Connecting to the relay.
  starting,

  /// Instructor: showing the code, waiting for a device.
  showingCode,

  /// Device: waiting for the user to type the code.
  enteringCode,

  /// Exchanging connection details and opening the direct channel.
  connecting,
  connected,
  failed,
}

enum CodeProblem {
  /// The relay cannot be reached (no internet).
  noInternet,

  /// Nobody answered for this code: wrong code or the instructor closed it.
  codeNotFound,

  /// Code accepted but the direct channel never opened (different Wi-Fi).
  timeout,

  /// This browser has no WebRTC.
  unsupported,
}

/// Drives one pairing by code.
///
/// * instructor: start → showingCode → connecting → connected
/// * device: start → enteringCode → (submit) connecting → connected
///
/// The device sends its offer to the instructor's code; the instructor
/// answers. Relay, connector and timing are injected for tests.
class CodePairing extends ChangeNotifier {
  CodePairing.instructor({
    required this.connector,
    required this.relay,
    required LinkRole device,
    Random? random,
    this.answerTimeout = const Duration(seconds: 15),
    this.connectTimeout = const Duration(seconds: 20),
    this.retryDelay = const Duration(seconds: 2),
    this.fixedCode,
    this.reverse = false,
  }) : isInstructor = true,
       allowedDevices = const {},
       peerRole = device,
       _random = random ?? Random.secure();

  CodePairing.device({
    required this.connector,
    required this.relay,
    required LinkRole myRole,
    this.reverse = false,
    this.allowedDevices = const {},
    Random? random,
    this.answerTimeout = const Duration(seconds: 15),
    this.connectTimeout = const Duration(seconds: 20),
    this.retryDelay = const Duration(seconds: 2),
  }) : isInstructor = false,
       fixedCode = null,
       peerRole = myRole,
       _random = random ?? Random.secure();

  // isInstructor denotes the code publisher in the original protocol.
  // In reverse mode the station publishes and the instructor initiates.
  final bool reverse;
  final Set<LinkRole> allowedDevices;
  LinkRole? matchedRole;
  LinkRole? scannedRole;
  final PeerConnector connector;
  final RelayChannel relay;
  final bool isInstructor;

  /// Instructor: the device being connected. Device: its own role.
  final LinkRole peerRole;
  final Duration answerTimeout;
  final Duration connectTimeout;

  /// Device: pause before sending the request again when the relay says the
  /// instructor is not there. Instructor: pause before reconnecting to the
  /// relay after the connection dropped.
  final Duration retryDelay;

  /// Instructor: reuse this code instead of a new random one (reconnecting
  /// a device that already knows it, see link_keeper.dart).
  final String? fixedCode;
  final Random _random;

  static const codeLength = 6;

  CodeStep _step = CodeStep.starting;
  CodeProblem? _problem;
  String? _code;
  StreamSubscription<RelayMessage>? _sub;
  StreamSubscription<bool>? _connSub;
  Timer? _timer;
  Timer? _retry;
  String? _offer;
  int _expired = 0;
  bool _reconnecting = false;
  bool _busy = false;
  bool _disposed = false;

  CodeStep get step => _step;
  CodeProblem? get problem => _problem;

  /// Technical step-by-step log, shown small on the pairing screen so a
  /// failure on real iPads can be reported from a screenshot.
  List<String> get log => List.unmodifiable(_log);
  final List<String> _log = [];
  final Stopwatch _clock = Stopwatch()..start();
  static const maxLogLines = 20;

  void _note(String message) {
    if (_disposed) return;
    final t = (_clock.elapsedMilliseconds / 1000).toStringAsFixed(1);
    _log.add('$t ${isInstructor ? 'I' : 'D'} $message');
    if (_log.length > maxLogLines) _log.removeAt(0);
    notifyListeners();
  }

  /// Technical reason of the last failure, shown small for bug reports.
  String? get detail => _detail;
  String? _detail;

  /// Instructor: the relay connection dropped and is being restored. The
  /// code stays the same; devices cannot reach it until this is false.
  bool get reconnecting => _reconnecting;

  /// Instructor: the code to show.
  String? get code => _code;

  /// The open channel once [step] is [CodeStep.connected].
  LinkTransport get transport => connector.transport;

  void _go(CodeStep step, {CodeProblem? problem}) {
    if (_disposed) return;
    _step = step;
    _problem = problem;
    if (step == CodeStep.failed || step == CodeStep.connected) {
      _timer?.cancel();
      _retry?.cancel();
      _sub?.cancel();
      relay.close();
    }
    notifyListeners();
  }

  String _newCode() => List.generate(codeLength, (_) => _random.nextInt(10)).join();

  /// Only digits, exactly [codeLength] of them (spaces are ignored).
  static String? normalize(String text) {
    final digits = text.replaceAll(RegExp(r'\s'), '');
    return RegExp('^[0-9]{$codeLength}\$').hasMatch(digits) ? digits : null;
  }

  String? _recoveryRoute;

  String _destination(String code) => _recoveryRoute == null
      ? (reverse ? "resqsim-station-v1-$code" : instructorRelayId(code))
      : 'resqsim-rejoin-$_recoveryRoute';

  Future<void> start({String? recoveryRoute}) async {
    _recoveryRoute = recoveryRoute;
    _go(CodeStep.starting);
    connector.onLog = (m) => _note('webrtc: $m');
    _note('app build $appVersion');
    _sub = relay.messages.listen(_onRelay);
    if (!isInstructor) {
      _go(CodeStep.enteringCode);
      return;
    }
    for (var attempt = 0; attempt < 3; attempt++) {
      final code = fixedCode ?? _newCode();
      try {
        _note(_recoveryRoute == null ? 'relay: connecting as ${_destination(code)}' : 'relay: rejoining');
        await relay.open(_destination(code));
        _code = code;
        _note('relay: online, waiting for a ${peerRole.name}');
        _go(CodeStep.showingCode);
        return;
      } on RelayIdTaken {
        if (fixedCode != null) {
          _note('relay: code $code still taken');
          _detail = 'code still registered on the relay';
          _go(CodeStep.failed, problem: CodeProblem.noInternet);
          return;
        }
        _note('relay: code taken, trying another');
        continue;
      } catch (e) {
        _note('relay: failed: $e');
        _detail = '$e';
        _go(CodeStep.failed, problem: CodeProblem.noInternet);
        return;
      }
    }
    _go(CodeStep.failed, problem: CodeProblem.noInternet);
  }

  /// Device: the user typed [text]. Returns false when it is not a code.
  Future<bool> submit(String text) async {
    if (isInstructor || _step != CodeStep.enteringCode) return false;
    final code = normalize(text);
    if (code == null) return false;
    _code = code;
    _go(CodeStep.connecting);
    final myId = 'resqsim-v1-device-${_newCode()}${_newCode()}';
    try {
      _note('relay: connecting as $myId');
      await relay.open(myId);
      _note('relay: online');
    } catch (e) {
      _note('relay: failed: $e');
      _detail = '$e';
      _go(CodeStep.failed, problem: CodeProblem.noInternet);
      return true;
    }
    final String offer;
    try {
      _note('webrtc: creating offer');
      offer = await connector.createOffer(peerRole);
      _note('offer: ${_describe(offer)}');
    } catch (e) {
      _note('webrtc: offer failed: $e');
      _detail = '$e';
      _go(CodeStep.failed, problem: CodeProblem.unsupported);
      return true;
    }
    _offer = offer;
    if (_disposed) return true;
    _note(_recoveryRoute == null ? 'relay: OFFER -> ${_destination(code)}' : 'relay: rejoin offer');
    relay.send(_destination(code), 'OFFER', offer);
    _timer = Timer(answerTimeout, () {
      _note('no ANSWER in ${answerTimeout.inSeconds} s');
      _detail = reverse
          ? 'No device answered this code'
          : _expired > 0
          ? 'relay: no instructor online with this code (tried ${_expired}x)'
          : 'relay delivered the request, the instructor did not answer';
      _go(CodeStep.failed, problem: CodeProblem.codeNotFound);
    });
    return true;
  }

  /// Device: the relay could not deliver the request. The instructor may be
  /// briefly reconnecting, so try again until [answerTimeout] runs out.
  void _resendLater() {
    _expired++;
    _retry?.cancel();
    _retry = Timer(retryDelay, () {
      final offer = _offer;
      final code = _code;
      if (_disposed || _step != CodeStep.connecting || offer == null || code == null) return;
      _note('relay: OFFER again');
      relay.send(_destination(code), 'OFFER', offer);
    });
  }

  /// Instructor: the relay connection dropped (Wi-Fi switch, screen lock).
  /// Reconnect under the same code so the device can still find it.
  Future<void> _reconnect() async {
    final code = _code;
    if (code == null || _reconnecting) return;
    _reconnecting = true;
    _note('relay: connection lost, reconnecting');
    while (!_disposed && _step == CodeStep.showingCode) {
      await Future<void>.delayed(retryDelay);
      if (_disposed || _step != CodeStep.showingCode) break;
      try {
        await relay.open(_destination(code));
        _note('relay: back online');
        break;
      } catch (e) {
        _note('relay: reconnect failed: $e');
        _detail = 'relay reconnect: $e';
      }
    }
    _reconnecting = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> _onRelay(RelayMessage msg) async {
    if (_disposed) return;
    _note('relay: got ${msg.type}${msg.src == null ? '' : ' from ${msg.src}'}');
    if (msg.type == RelayMessage.closed) {
      if (isInstructor && _step == CodeStep.showingCode) unawaited(_reconnect());
      return;
    }
    if (msg.type == 'EXPIRE' && !isInstructor && _step == CodeStep.connecting && _timer != null) {
      _resendLater();
      return;
    }
    if (_busy) {
      _note('ignored: busy with the previous message');
      return;
    }
    final payload = msg.payload;
    if (payload == null) return;
    final Signal signal;
    try {
      signal = Signal.decode(payload);
    } on FormatException catch (e) {
      _note('ignored: not a ResQSim message (${e.message})');
      return;
    }
    _busy = true;
    try {
      if (isInstructor && msg.type == 'OFFER' && _step == CodeStep.showingCode && msg.src != null) {
        if (signal.type != SignalType.offer || signal.role != (reverse ? LinkRole.instructor : peerRole)) {
          _note('ignored: ${signal.role.name} ${signal.type.name}, waiting for a ${peerRole.name}');
          return;
        }
        _go(CodeStep.connecting);
        _note('offer: ${_describe(payload)}');
        _note('webrtc: creating answer');
        final answer = await connector.answerOffer(signal, reverse ? peerRole : LinkRole.instructor);
        if (_disposed) return;
        _note('answer: ${_describe(answer)}');
        _note('relay: ANSWER -> ${msg.src}');
        relay.send(msg.src!, 'ANSWER', answer);
        _waitForChannel();
      } else if (!isInstructor && msg.type == 'ANSWER' && _step == CodeStep.connecting && _timer != null) {
        if (reverse && msg.src != _destination(_code!)) return;
        final validRole = reverse
            ? allowedDevices.contains(signal.role) && (scannedRole == null || signal.role == scannedRole)
            : signal.role == LinkRole.instructor;
        if (signal.type != SignalType.answer || !validRole) {
          _note('ignored: ${signal.role.name} ${signal.type.name}');
          return;
        }
        _timer?.cancel();
        _retry?.cancel();
        if (reverse) matchedRole = signal.role;
        _note('answer: ${_describe(payload)}');
        await connector.acceptAnswer(signal);
        _note('webrtc: answer accepted, opening the direct channel');
        _waitForChannel();
      } else {
        _note('ignored: ${msg.type} while ${_step.name}');
      }
    } catch (e) {
      _note('failed: $e');
      _detail = '$e';
      _go(CodeStep.failed, problem: CodeProblem.unsupported);
    } finally {
      _busy = false;
    }
  }

  /// Candidate addresses of a connection code, for the log.
  static String _describe(String code) {
    try {
      return 'candidates ${Signal.decode(code).candidates.join(', ')}';
    } on FormatException {
      return 'unreadable';
    }
  }

  void _waitForChannel() {
    if (_disposed) return;
    void done() {
      _note('direct channel open');
      _connSub?.cancel();
      _go(CodeStep.connected);
    }

    if (transport.isConnected) return done();
    _connSub = transport.connection.listen((up) {
      if (up) done();
    });
    _timer?.cancel();
    _timer = Timer(connectTimeout, () {
      _note('direct channel did not open in ${connectTimeout.inSeconds} s');
      _detail = 'WebRTC direct channel did not open (see log)';
      _connSub?.cancel();
      _go(CodeStep.failed, problem: CodeProblem.timeout);
    });
  }

  /// Stops timers and the relay. Does not close the direct connection: once
  /// connected it is handed over to the link.
  @override
  void dispose() {
    connector.onLog = null;
    _disposed = true;
    _timer?.cancel();
    _retry?.cancel();
    _sub?.cancel();
    _connSub?.cancel();
    relay.close();
    super.dispose();
  }
}
