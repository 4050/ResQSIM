// A bidirectional text channel between two devices. Pure Dart: concrete
// browser transports live in lib/platform/, the in-process loopback below is
// used by tests and needs no network.

import 'dart:async';

abstract interface class RouteDiagnostics {
  String get route;
  Stream<String> get routeChanges;
}

abstract class LinkTransport {
  /// Text messages from the other side.
  Stream<String> get messages;

  /// True while the channel is open; emits on every change.
  Stream<bool> get connection;

  bool get isConnected;

  /// Sends one message. Ignored while disconnected (state is resent by the
  /// heartbeat once the link is back).
  void send(String message);

  Future<void> close();
}

/// Two connected in-memory ends. Messages are delivered asynchronously, like
/// on a real network.
class LoopbackTransport implements LinkTransport {
  LoopbackTransport._();

  static (LoopbackTransport, LoopbackTransport) pair() {
    final a = LoopbackTransport._();
    final b = LoopbackTransport._();
    a._peer = b;
    b._peer = a;
    a._setConnected(true);
    b._setConnected(true);
    return (a, b);
  }

  late LoopbackTransport _peer;
  final _messages = StreamController<String>.broadcast();
  final _connection = StreamController<bool>.broadcast();
  bool _connected = false;

  /// Messages sent by this end, for tests.
  final List<String> sent = [];

  @override
  Stream<String> get messages => _messages.stream;

  @override
  Stream<bool> get connection => _connection.stream;

  @override
  bool get isConnected => _connected;

  void _setConnected(bool value) {
    if (_connected == value) return;
    _connected = value;
    _connection.add(value);
  }

  @override
  void send(String message) {
    if (!_connected) return;
    sent.add(message);
    scheduleMicrotask(() {
      if (_peer._connected) _peer._messages.add(message);
    });
  }

  /// Simulates the network dropping and coming back.
  void setLinkUp(bool up) {
    _setConnected(up);
    _peer._setConnected(up);
  }

  @override
  Future<void> close() async {
    setLinkUp(false);
    await _messages.close();
    await _connection.close();
  }
}
