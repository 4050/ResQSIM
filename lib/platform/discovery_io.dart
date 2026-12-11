import 'dart:async';

import 'package:bonsoir/bonsoir.dart';

import '../link/wifi.dart';

/// Bonjour advertising and browsing (iOS NSNetService, Android NSD).
class BonjourDiscovery implements Discovery {
  BonsoirBroadcast? _broadcast;
  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _sub;
  StreamController<List<Endpoint>>? _found;

  @override
  Future<void> advertise(String name, int port) async {
    await _broadcast?.stop();
    final b = BonsoirBroadcast(
      service: BonsoirService(name: name, type: linkServiceType, port: port),
    );
    _broadcast = b;
    await b.initialize();
    await b.start();
  }

  @override
  Stream<List<Endpoint>> browse() {
    final out = StreamController<List<Endpoint>>.broadcast();
    _found = out;
    final tablets = FoundTablets();
    () async {
      final d = BonsoirDiscovery(type: linkServiceType);
      _discovery = d;
      await d.initialize();
      _sub = d.eventStream?.listen((event) {
        final changed = switch (event) {
          BonsoirDiscoveryServiceFoundEvent(:final service) => () {
            d.serviceResolver.resolveService(service);
            return false;
          }(),
          BonsoirDiscoveryServiceResolvedEvent(:final service) || BonsoirDiscoveryServiceUpdatedEvent(:final service) =>
            tablets.resolved(service.name, service.hostAddresses, service.port),
          BonsoirDiscoveryServiceLostEvent(:final service) => tablets.lost(service.name),
          _ => false,
        };
        if (changed && !out.isClosed) out.add(tablets.list);
      });
      await d.start();
    }();
    return out.stream;
  }

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    await _discovery?.stop();
    await _broadcast?.stop();
    await _found?.close();
    _discovery = null;
    _broadcast = null;
  }
}
