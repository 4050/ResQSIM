import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/link_protocol.dart';
import 'code_pairing.dart';
import 'link_transport.dart';
import 'peer_connector.dart';

/// One temporary relay registration, with an independent WebRTC handshake
/// per vacant role. Established transports belong to the caller.
class PairingRoom extends ChangeNotifier {
  PairingRoom({required this.relay, required this.connector, required this.onJoined, Random? random})
    : _random = random ?? Random.secure();

  final RelayChannel relay;
  final PeerConnector? Function() connector;
  final void Function(LinkRole role, LinkTransport transport, String code) onJoined;
  final Random _random;
  final _slots = <LinkRole, CodePairing>{};
  StreamSubscription<RelayMessage>? _events;
  String? _code;
  bool _closed = false;
  bool _started = false;
  CodeProblem? _problem;

  String? get code => _code;
  CodeProblem? get problem => _problem;
  bool get closed => _closed;
  CodeStep? step(LinkRole role) => _slots[role]?.step;
  CodeProblem? failure(LinkRole role) => _slots[role]?.problem;

  Future<void> open(Set<LinkRole> roles) async {
    if (_started || _closed) return;
    if (roles.isEmpty || roles.contains(LinkRole.instructor)) {
      throw ArgumentError.value(roles, 'roles');
    }
    _started = true;
    final vacant = roles.toList();
    _events = relay.messages.listen((event) {
      if (event.type == RelayMessage.closed) _finish(CodeProblem.noInternet);
    });
    for (var i = 0; i < 3; i++) {
      final digits = List.generate(CodePairing.codeLength, (_) => _random.nextInt(10)).join();
      try {
        await relay.open(instructorRelayId(digits));
      } on RelayIdTaken {
        if (_closed) return;
        continue;
      } catch (error) {
        debugPrint('Cannot register pairing room: $error');
        _finish(CodeProblem.noInternet);
        return;
      }
      if (_closed) return;
      _code = digits;
      for (final role in vacant) {
        _listen(role);
        if (_closed) return;
      }
      notifyListeners();
      return;
    }
    _finish(CodeProblem.noInternet);
  }

  void retry(LinkRole role) {
    if (step(role) != CodeStep.failed) return;
    _release(role);
    _listen(role);
  }

  void _listen(LinkRole role) {
    final peer = connector();
    if (peer == null) {
      _finish(CodeProblem.unsupported);
      return;
    }
    final flow = CodePairing.instructor(connector: peer, relay: _RoomChannel(relay), device: role, fixedCode: _code);
    _slots[role] = flow;
    var previous = flow.step;
    flow.addListener(() {
      if (_closed || flow.step == previous || _slots[role] != flow) return;
      previous = flow.step;
      if (flow.step == CodeStep.connected) {
        // Leave the pairing notifier before releasing it or updating the UI.
        scheduleMicrotask(() {
          if (_closed || _slots[role] != flow) return;
          _release(role, keepTransport: true);
          onJoined(role, flow.transport, _code!);
          if (_closed) return;
          if (_slots.isEmpty) {
            _finish(null);
          } else {
            notifyListeners();
          }
        });
      } else {
        notifyListeners();
      }
    });
    unawaited(flow.start());
  }

  void _release(LinkRole role, {bool keepTransport = false}) {
    final flow = _slots.remove(role)!;
    flow.dispose();
    if (!keepTransport) unawaited(flow.connector.close());
  }

  void _finish(CodeProblem? error, {bool notify = true}) {
    if (_closed) return;
    _closed = true;
    _problem = error;
    _code = null;
    unawaited(_events?.cancel());
    for (final role in _slots.keys.toList()) {
      _release(role);
    }
    unawaited(relay.close());
    if (notify) notifyListeners();
  }

  @override
  void dispose() {
    _finish(null, notify: false);
    super.dispose();
  }
}

/// CodePairing filters offers by role. Only the room owns the socket.
class _RoomChannel implements RelayChannel {
  _RoomChannel(this.relay);
  final RelayChannel relay;

  @override
  Stream<RelayMessage> get messages => relay.messages.where((event) => event.type == 'OFFER');

  @override
  Future<void> open(String id) async {}

  @override
  Future<void> close() async {}

  @override
  void send(String dst, String type, String payload) => relay.send(dst, type, payload);
}
