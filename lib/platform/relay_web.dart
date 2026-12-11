// PeerJS cloud relay over a browser WebSocket. Used only while pairing: the
// two iPads swap their connection details through it, then it is closed.
// Protocol: https://github.com/peers/peerjs-server (OPEN, ID-TAKEN, OFFER,
// ANSWER, EXPIRE, HEARTBEAT). Offers and answers are wrapped PeerJS-style, see
// lib/link/relay_payload.dart.

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';

import 'package:web/web.dart' as web;

import '../link/code_pairing.dart';
import '../link/relay_payload.dart';

/// Relay address; can be replaced at build time with
/// `--dart-define=RELAY_URL=wss://host:port/peerjs?key=...` (self-hosted
/// PeerServer, or a local one in end-to-end tests).
const relayUrl = String.fromEnvironment('RELAY_URL', defaultValue: 'wss://0.peerjs.com:443/peerjs?key=peerjs');

RelayChannel? createRelay() => PeerJsRelay(relayUrl);

class PeerJsRelay implements RelayChannel {
  PeerJsRelay(this.baseUrl);

  final String baseUrl;

  /// PeerJS-style connection id, one per pairing.
  final String _connectionId = 'dc_${List.generate(10, (_) => Random.secure().nextInt(36).toRadixString(36)).join()}';
  web.WebSocket? _ws;
  Timer? _heartbeat;
  final _messages = StreamController<RelayMessage>.broadcast();

  @override
  Stream<RelayMessage> get messages => _messages.stream;

  @override
  Future<void> open(String id) {
    final token = List.generate(12, (_) => Random.secure().nextInt(36).toRadixString(36)).join();
    _heartbeat?.cancel();
    final ws = web.WebSocket('$baseUrl&id=${Uri.encodeQueryComponent(id)}&token=$token');
    _ws = ws;
    final opened = Completer<void>();
    ws.onmessage = ((web.MessageEvent e) {
      final data = e.data;
      if (data == null || !data.isA<JSString>()) return;
      final Object? json;
      try {
        json = jsonDecode((data as JSString).toDart);
      } on FormatException {
        return;
      }
      if (json is! Map) return;
      final type = json['type'];
      switch (type) {
        case 'OPEN':
          if (!opened.isCompleted) opened.complete();
        case 'ID-TAKEN' when !opened.isCompleted:
          opened.completeError(RelayIdTaken());
        case 'ERROR' when !opened.isCompleted:
          opened.completeError(StateError('relay error: ${json['payload']}'));
        case String():
          final payload = json['payload'];
          // After the connection is open, ERROR and the like also go to the
          // pairing so they show up in its log.
          _messages.add(RelayMessage(type, src: json['src'] as String?, payload: unwrapRelayPayload(payload)));
      }
    }).toJS;
    ws.onerror = ((web.Event _) {
      if (!opened.isCompleted) opened.completeError(StateError('relay unreachable'));
    }).toJS;
    ws.onclose = ((web.Event _) {
      if (!opened.isCompleted) {
        opened.completeError(StateError('relay closed'));
      } else if (identical(_ws, ws)) {
        // Dropped after it was open: let the pairing reconnect.
        _heartbeat?.cancel();
        _ws = null;
        _messages.add(const RelayMessage(RelayMessage.closed));
      }
    }).toJS;
    _heartbeat = Timer.periodic(const Duration(seconds: 5), (_) {
      if (ws.readyState == web.WebSocket.OPEN) ws.send(jsonEncode({'type': 'HEARTBEAT'}).toJS);
    });
    return opened.future.timeout(const Duration(seconds: 10));
  }

  @override
  void send(String dst, String type, String payload) {
    final ws = _ws;
    if (ws == null || ws.readyState != web.WebSocket.OPEN) return;
    final Object body;
    try {
      body = wrapRelayPayload(payload, _connectionId);
    } on FormatException {
      return; // only connection codes are sent through the relay
    }
    ws.send(jsonEncode({'type': type, 'dst': dst, 'payload': body}).toJS);
  }

  @override
  Future<void> close() async {
    _heartbeat?.cancel();
    final ws = _ws;
    _ws = null;
    if (ws == null) return;
    if (ws.readyState == web.WebSocket.OPEN) ws.send(jsonEncode({'type': 'LEAVE'}).toJS);
    ws.close();
  }
}
