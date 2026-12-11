import 'dart:async';
import 'dart:io';

import '../link/link_transport.dart';
import '../link/wifi.dart';
import 'discovery_io.dart';

/// Sockets of the native app. Widget tests run on the Dart VM too; they get
/// fakes instead of real sockets.
WifiNet? createWifiNet() => _underTest ? null : IoWifiNet();

bool get _underTest => Platform.environment.containsKey('FLUTTER_TEST');

class IoWifiNet implements WifiNet {
  @override
  Future<LinkServer> serve({int port = linkPort}) async {
    final http = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
    return _IoServer(http);
  }

  @override
  Future<LinkTransport> connect(Endpoint endpoint, {Duration timeout = const Duration(seconds: 5)}) async {
    final ws = await WebSocket.connect('ws://${endpoint.host}:${endpoint.port}/link').timeout(timeout);
    ws.pingInterval = const Duration(seconds: 2);
    return WebSocketTransport(ws);
  }

  @override
  Future<List<String>> localAddresses() async {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    return [
      for (final i in interfaces)
        for (final a in i.addresses)
          if (!a.isLoopback && !a.isLinkLocal) a.address,
    ];
  }
}

class _IoServer implements LinkServer {
  _IoServer(this._http) {
    _http.listen((req) async {
      if (req.uri.path != '/link' || !WebSocketTransformer.isUpgradeRequest(req)) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }
      final ws = await WebSocketTransformer.upgrade(req);
      ws.pingInterval = const Duration(seconds: 2);
      _clients.add(WebSocketTransport(ws));
    });
  }

  final HttpServer _http;
  final _clients = StreamController<LinkTransport>.broadcast();

  @override
  int get port => _http.port;

  @override
  Stream<LinkTransport> get clients => _clients.stream;

  @override
  Future<void> close() async {
    await _http.close(force: true);
    await _clients.close();
  }
}

/// One WebSocket as a [LinkTransport]. Open when created; a missed ping
/// (Wi-Fi gone) or either side closing ends it for good.
class WebSocketTransport implements LinkTransport {
  WebSocketTransport(this._ws) {
    _ws.listen(
      (data) {
        if (data is String) _messages.add(data);
      },
      onDone: _ended,
      onError: (_) => _ended(),
      cancelOnError: true,
    );
  }

  final WebSocket _ws;
  final _messages = StreamController<String>.broadcast();
  final _connection = StreamController<bool>.broadcast();
  bool _connected = true;

  @override
  Stream<String> get messages => _messages.stream;

  @override
  Stream<bool> get connection => _connection.stream;

  @override
  bool get isConnected => _connected;

  void _ended() {
    if (!_connected) return;
    _connected = false;
    _connection.add(false);
  }

  @override
  void send(String message) {
    if (_connected) _ws.add(message);
  }

  @override
  Future<void> close() async {
    _ended();
    await _ws.close();
    await _messages.close();
    await _connection.close();
  }
}

/// Bonjour on the native app.
Discovery? createDiscovery() => _underTest ? null : BonjourDiscovery();
