import 'dart:async';
import 'dart:math';

import '../engine/link_protocol.dart';
import 'link_transport.dart';

/// One watchdog per paired channel. Count missed probes rather than wall
/// time so a suspended browser gets a chance to drain its message queue.
class LinkWatch {
  LinkWatch(this.transport, this.isInstructor, this.onLost) {
    _messages = transport.messages.listen(_receive);
    _connection = transport.connection.listen((up) {
      if (!up) _lost();
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    if (isInstructor) {
      final random = Random.secure();
      _route = List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      _tick();
    }
  }

  final LinkTransport transport;
  final bool isInstructor;
  final void Function(String route) onLost;
  late final StreamSubscription<String> _messages;
  late final StreamSubscription<bool> _connection;
  late final Timer _timer;
  String? _route;
  bool _confirmed = false;
  bool _stopped = false;
  int _sent = 0;
  int _received = 0;
  int _misses = 0;

  void _tick() {
    if (!transport.isConnected) return _lost();
    if (_confirmed && ++_misses >= 3) return _lost();
    // Older peers ignore probes and retain the existing manual reconnect.
    if (isInstructor && (_confirmed || _sent < 5)) {
      _send('ping', ++_sent);
    }
  }

  void _send(String kind, int seq) {
    transport.send(ProbeMessage(kind, _route!, seq).encode());
  }

  void _receive(String text) {
    if (_stopped || !text.contains('"probe"')) return;
    final LinkMessage msg;
    try {
      msg = LinkMessage.decode(text);
    } on FormatException {
      return;
    }
    if (msg is! ProbeMessage || (_route != null && msg.route != _route)) return;
    if (msg.kind == 'leave') {
      if (_confirmed) dispose();
      return;
    }
    if (msg.seq <= _received) return;
    if (isInstructor) {
      if (msg.kind != 'pong' || msg.seq > _sent || msg.seq <= _sent - 3) return;
    } else {
      if (msg.kind != 'ping') return;
      _route = msg.route;
      _send('pong', msg.seq);
    }
    _received = msg.seq;
    _confirmed = true;
    _misses = 0;
  }

  void _lost() {
    if (_stopped) return;
    dispose();
    if (_confirmed) onLost(_route!);
  }

  void dispose({bool leaving = false}) {
    if (_stopped) return;
    _stopped = true;
    _timer.cancel();
    unawaited(_messages.cancel());
    unawaited(_connection.cancel());
    if (leaving && _confirmed && transport.isConnected) _send('leave', 0);
  }
}
