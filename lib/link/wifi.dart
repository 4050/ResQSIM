// Wi-Fi link for the native app: the instructor tablet runs a WebSocket
// server, the monitor and the ventilator find it on the local network and
// connect to it. Pure Dart: sockets live in lib/platform/wifi_io.dart,
// network discovery in lib/platform/ (Bonjour).

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ui/patient_controller.dart';
import 'instructor_link.dart';
import 'link_transport.dart';

/// Port of the instructor server. Fixed, so a device can also connect by
/// typing only the address.
const linkPort = 47800;

/// Bonjour service type the instructor tablet advertises.
const linkServiceType = '_resqsim._tcp';

/// Where an instructor tablet can be reached.
@immutable
class Endpoint {
  const Endpoint(this.host, {this.port = linkPort, this.name});

  final String host;
  final int port;

  /// Name shown in the list of found tablets.
  final String? name;

  /// Parses "192.168.1.20" or "192.168.1.20:47800"; null when invalid.
  static Endpoint? parse(String text) {
    final t = text.trim();
    if (t.isEmpty || t.contains(' ')) return null;
    final colon = t.lastIndexOf(':');
    if (colon < 0) return Endpoint(t);
    final port = int.tryParse(t.substring(colon + 1));
    final host = t.substring(0, colon);
    if (port == null || port <= 0 || port > 65535 || host.isEmpty) return null;
    return Endpoint(host, port: port);
  }

  String get address => port == linkPort ? host : '$host:$port';

  @override
  bool operator ==(Object other) => other is Endpoint && other.host == host && other.port == port;

  @override
  int get hashCode => Object.hash(host, port);

  @override
  String toString() => 'Endpoint($host:$port, $name)';
}

/// The instructor's server: every device that connects is a new client.
abstract class LinkServer {
  int get port;
  Stream<LinkTransport> get clients;
  Future<void> close();
}

/// Sockets on the local network; null on the web.
abstract class WifiNet {
  Future<LinkServer> serve({int port = linkPort});

  /// Opens a connection, or throws when the tablet cannot be reached.
  Future<LinkTransport> connect(Endpoint endpoint, {Duration timeout = const Duration(seconds: 5)});

  /// IPv4 addresses of this iPad on the local network, to show to the user.
  Future<List<String>> localAddresses();
}

/// Finds instructor tablets on the local network (Bonjour).
abstract class Discovery {
  /// Instructor: announce the server.
  Future<void> advertise(String name, int port);

  /// Device: the tablets currently found; emits on every change.
  Stream<List<Endpoint>> browse();

  Future<void> stop();
}

/// A device's link to the instructor that reconnects by itself after Wi-Fi
/// drops or the instructor app restarts, so nobody has to pair again.
class ReconnectingTransport implements LinkTransport {
  ReconnectingTransport(this.net, this.endpoint, {this.retryDelay = const Duration(seconds: 2)}) {
    _attempt();
  }

  final WifiNet net;
  final Endpoint endpoint;
  final Duration retryDelay;

  final _messages = StreamController<String>.broadcast();
  final _connection = StreamController<bool>.broadcast();
  LinkTransport? _current;
  StreamSubscription<String>? _msgSub;
  StreamSubscription<bool>? _connSub;
  Timer? _retry;
  bool _closed = false;
  bool _connected = false;

  /// Connection attempts so far, for tests and the status line.
  int attempts = 0;

  @override
  Stream<String> get messages => _messages.stream;

  @override
  Stream<bool> get connection => _connection.stream;

  @override
  bool get isConnected => _connected;

  void _set(bool up) {
    if (_connected == up || _closed) return;
    _connected = up;
    _connection.add(up);
  }

  Future<void> _attempt() async {
    if (_closed) return;
    attempts++;
    try {
      final t = await net.connect(endpoint);
      if (_closed) {
        await t.close();
        return;
      }
      _current = t;
      _msgSub = t.messages.listen((m) {
        if (!_closed) _messages.add(m);
      });
      _connSub = t.connection.listen((up) {
        if (!up) _lost();
      });
      if (t.isConnected) {
        _set(true);
      } else {
        _lost();
      }
    } catch (_) {
      _scheduleRetry();
    }
  }

  void _lost() {
    final t = _current;
    _current = null;
    _msgSub?.cancel();
    _connSub?.cancel();
    t?.close();
    _set(false);
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_closed) return;
    _retry?.cancel();
    _retry = Timer(retryDelay, _attempt);
  }

  @override
  void send(String message) {
    if (_connected) _current?.send(message);
  }

  @override
  Future<void> close() async {
    _set(false);
    _closed = true;
    _retry?.cancel();
    await _msgSub?.cancel();
    await _connSub?.cancel();
    await _current?.close();
    await _messages.close();
    await _connection.close();
  }
}

/// Instructor side: runs the server and keeps one [InstructorLink] per
/// connected device (star topology).
class InstructorHub extends ChangeNotifier {
  InstructorHub(this.controller, this.server, {this.heartbeat = const Duration(seconds: 1)}) {
    _sub = server.clients.listen(_onClient);
  }

  final PatientController controller;
  final LinkServer server;
  final Duration heartbeat;
  late final StreamSubscription<LinkTransport> _sub;
  final List<InstructorLink> _links = [];
  bool _disposed = false;

  /// Devices currently linked.
  List<InstructorLink> get links => List.unmodifiable(_links);

  /// A patient monitor has connected and said hello.
  bool get monitorConnected => _links.any((l) => l.monitorConnected);

  bool get versionMismatch => _links.any((l) => l.versionMismatch);

  void _onClient(LinkTransport transport) {
    final link = InstructorLink(controller, transport, heartbeat: heartbeat);
    _links.add(link);
    link.addListener(notifyListeners);
    late final StreamSubscription<bool> sub;
    sub = transport.connection.listen((up) {
      if (up) return;
      sub.cancel();
      _drop(link);
    });
    notifyListeners();
  }

  void _drop(InstructorLink link) {
    if (_disposed || !_links.remove(link)) return;
    link.removeListener(notifyListeners);
    link.dispose();
    link.transport.close();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub.cancel();
    for (final l in _links) {
      l.removeListener(notifyListeners);
      l.dispose();
      l.transport.close();
    }
    _links.clear();
    server.close();
    super.dispose();
  }
}

/// Instructor tablets found so far, by service name. Fed by the platform
/// discovery (found, resolved, lost); kept here so it is unit-tested.
class FoundTablets {
  final Map<String, Endpoint> _byName = {};

  List<Endpoint> get list {
    final l = _byName.values.toList()..sort((a, b) => (a.name ?? a.host).compareTo(b.name ?? b.host));
    return List.unmodifiable(l);
  }

  /// A service resolved to [hosts]; IPv4 is preferred (simpler to read and
  /// type). Returns true when the list changed.
  bool resolved(String name, List<String> hosts, int port) {
    if (hosts.isEmpty) return false;
    final host = hosts.firstWhere((h) => !h.contains(':'), orElse: () => hosts.first);
    final e = Endpoint(host, port: port, name: name);
    final old = _byName[name];
    if (old == e && old?.name == name) return false;
    _byName[name] = e;
    return true;
  }

  bool lost(String name) => _byName.remove(name) != null;
}
