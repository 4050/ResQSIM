import 'dart:async';

import 'package:flutter/foundation.dart';

import '../engine/link_protocol.dart';
import 'link_transport.dart';
import 'peer_connector.dart';
import 'qr_codec.dart';
import 'signal_codec.dart';

/// Steps of pairing two devices by QR codes.
enum PairingStep {
  /// Waiting for camera permission and preparing the connection.
  starting,

  /// Device: showing its code to the instructor tablet.
  showingOffer,

  /// Reading the other device's code with the camera.
  scanning,

  /// Instructor: showing its reply code to the device.
  showingAnswer,

  /// Codes swapped, waiting for the channel to open.
  connecting,
  connected,
  failed,
}

enum PairingProblem { cameraDenied, wrongCode, timeout, unsupported }

/// Drives one pairing:
///
/// * device (monitor, ventilator): start → showingOffer → (scanAnswer)
///   scanning → connecting → connected
/// * instructor: start → scanning → showingAnswer → connected
///
/// So the instructor tablet scans each device first. WebRTC without a server
/// needs the reply to travel back too, so the device then scans the
/// instructor's reply once.
///
/// The connector, camera and QR decoder are injected, so the whole flow is
/// tested with fakes.
class PairingFlow extends ChangeNotifier {
  PairingFlow.instructor({
    required this.connector,
    required this.camera,
    required LinkRole device,
    this.decode = decodeQr,
    this.scanInterval = const Duration(milliseconds: 250),
    this.connectTimeout = const Duration(seconds: 20),
  }) : isInstructor = true,
       peerRole = device;

  PairingFlow.device({
    required this.connector,
    required this.camera,
    required LinkRole myRole,
    this.decode = decodeQr,
    this.scanInterval = const Duration(milliseconds: 250),
    this.connectTimeout = const Duration(seconds: 20),
  }) : isInstructor = false,
       peerRole = myRole;

  final PeerConnector connector;
  final QrCamera camera;
  final bool isInstructor;

  /// Instructor: the device being connected. Device: its own role.
  final LinkRole peerRole;
  final String? Function(int width, int height, Int32List argb) decode;
  final Duration scanInterval;
  final Duration connectTimeout;

  PairingStep _step = PairingStep.starting;
  PairingProblem? _problem;
  String? _code;
  Timer? _scanTimer;
  StreamSubscription<bool>? _connSub;
  Timer? _timeout;
  bool _busy = false;
  bool _disposed = false;

  PairingStep get step => _step;

  /// Why the last attempt failed, or why the last scanned code was refused.
  PairingProblem? get problem => _problem;

  /// The code to show as a QR in [PairingStep.showingOffer] and
  /// [PairingStep.showingAnswer].
  String? get code => _code;

  /// The open channel once [step] is [PairingStep.connected].
  LinkTransport get transport => connector.transport;

  void _go(PairingStep step, {PairingProblem? problem}) {
    if (_disposed) return;
    _step = step;
    _problem = problem;
    notifyListeners();
  }

  Future<void> start() async {
    _go(PairingStep.starting);
    try {
      // The camera first: on iPad it also unlocks local addresses for WebRTC.
      await camera.start();
    } catch (_) {
      _go(PairingStep.failed, problem: PairingProblem.cameraDenied);
      return;
    }
    if (!isInstructor) {
      try {
        _code = await connector.createOffer(peerRole);
      } catch (_) {
        _go(PairingStep.failed, problem: PairingProblem.unsupported);
        return;
      }
      _go(PairingStep.showingOffer);
    } else {
      _startScanning();
    }
  }

  /// Device: the instructor has read this code and shows its reply; read it now.
  void scanAnswer() {
    if (!isInstructor && _step == PairingStep.showingOffer) _startScanning();
  }

  void _startScanning() {
    _go(PairingStep.scanning, problem: _problem);
    _scanTimer?.cancel();
    _scanTimer = Timer.periodic(scanInterval, (_) => scanOnce());
  }

  /// Reads one camera frame. Public for tests; normally called by a timer.
  Future<void> scanOnce() async {
    if (_step != PairingStep.scanning || _busy) return;
    final frame = camera.grabFrame();
    if (frame == null) return;
    final text = decode(frame.$1, frame.$2, frame.$3);
    if (text == null) return;
    final Signal signal;
    try {
      signal = Signal.decode(text);
    } on FormatException {
      _go(PairingStep.scanning, problem: PairingProblem.wrongCode);
      return;
    }
    final expectedType = isInstructor ? SignalType.offer : SignalType.answer;
    final expectedRole = isInstructor ? peerRole : LinkRole.instructor;
    if (signal.type != expectedType || signal.role != expectedRole) {
      _go(PairingStep.scanning, problem: PairingProblem.wrongCode);
      return;
    }
    _busy = true;
    _scanTimer?.cancel();
    try {
      if (isInstructor) {
        _code = await connector.answerOffer(signal, LinkRole.instructor);
        _go(PairingStep.showingAnswer);
      } else {
        await connector.acceptAnswer(signal);
        _go(PairingStep.connecting);
      }
      camera.stop();
      _waitForChannel();
    } catch (_) {
      _go(PairingStep.failed, problem: PairingProblem.unsupported);
    } finally {
      _busy = false;
    }
  }

  void _waitForChannel() {
    void done() {
      _timeout?.cancel();
      _connSub?.cancel();
      _go(PairingStep.connected);
    }

    if (transport.isConnected) return done();
    _connSub = transport.connection.listen((up) {
      if (up) done();
    });
    _timeout = Timer(connectTimeout, () {
      _connSub?.cancel();
      _go(PairingStep.failed, problem: PairingProblem.timeout);
    });
  }

  /// Stops the camera and timers. Does not close the connection: once
  /// connected, the transport is handed over to the link.
  @override
  void dispose() {
    _disposed = true;
    _scanTimer?.cancel();
    _timeout?.cancel();
    _connSub?.cancel();
    camera.stop();
    super.dispose();
  }
}
