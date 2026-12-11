import 'dart:async';

import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/wifi.dart';

/// Network where every connect creates a loopback pair; the server end is
/// kept in [serverEnds].
class FakeWifiNet implements WifiNet {
  bool reachable = true;
  final List<(Endpoint, LoopbackTransport)> serverEnds = [];

  /// The device ends handed to the app, in the same order.
  final List<LoopbackTransport> deviceEnds = [];
  final FakeServer server = FakeServer();
  List<String> addresses = const ['192.168.1.20'];

  @override
  Future<LinkTransport> connect(Endpoint endpoint, {Duration timeout = const Duration(seconds: 5)}) async {
    if (!reachable) throw StateError('unreachable');
    final (device, instructor) = LoopbackTransport.pair();
    serverEnds.add((endpoint, instructor));
    deviceEnds.add(device);
    return device;
  }

  @override
  Future<LinkServer> serve({int port = linkPort}) async => server;

  @override
  Future<List<String>> localAddresses() async => addresses;
}

class FakeServer implements LinkServer {
  final _clients = StreamController<LinkTransport>.broadcast();
  bool closed = false;

  void accept(LinkTransport t) => _clients.add(t);

  @override
  Stream<LinkTransport> get clients => _clients.stream;

  @override
  int get port => linkPort;

  @override
  Future<void> close() async => closed = true;
}

class FakeDiscovery implements Discovery {
  final _found = StreamController<List<Endpoint>>.broadcast();
  (String, int)? advertised;
  bool stopped = false;

  void found(List<Endpoint> list) => _found.add(list);

  @override
  Future<void> advertise(String name, int port) async => advertised = (name, port);

  @override
  Stream<List<Endpoint>> browse() => _found.stream;

  @override
  Future<void> stop() async => stopped = true;
}
