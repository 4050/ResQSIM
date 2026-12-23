import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim_network/resqsim_network.dart';

class _Endpoint implements NetworkEndpoint {
  _Endpoint(this.transport);

  @override
  LinkTransport transport;
  bool disposed = false;

  @override
  void attach(LinkTransport transport) => this.transport = transport;

  @override
  void dispose() => disposed = true;
}

NetworkEngine<_Endpoint> _engine(LinkRole role) => NetworkEngine(
  role: role,
  createEndpoint: (_, transport) => _Endpoint(transport),
  factories: const LinkFactories(stationOnLaunch: false),
);

void main() {
  const monitor = LinkRole.monitor;
  const vent = LinkRole.ventilator;

  test('disconnecting the monitor leaves ventilation running', () {
    final network = _engine(LinkRole.instructor)..start(native: false);
    final a = LoopbackTransport.pair().$1;
    final b = LoopbackTransport.pair().$1;
    network.connect(monitor, a);
    network.connect(vent, b);
    final first = network.links[monitor]!;
    network.disconnect(monitor);
    expect(first.disposed, isTrue);
    expect(a.isConnected, isFalse);
    expect(b.isConnected, isTrue);
    expect(network.vacant, {monitor});
    network.dispose();
    expect(b.isConnected, isFalse);
  });

  test('pairing a lost device again keeps its endpoint', () {
    final network = _engine(LinkRole.instructor)..start(native: false);
    addTearDown(network.dispose);
    final old = LoopbackTransport.pair().$1;
    network.connect(vent, old, code: '123456');
    final endpoint = network.links[vent]!;
    final keeper = network.keepers[vent];
    old.setLinkUp(false);

    final next = LoopbackTransport.pair().$1;
    network.connect(vent, next, code: '654321');
    expect(network.links[vent], same(endpoint));
    expect(endpoint.disposed, isFalse);
    expect(endpoint.transport, same(next));
    expect(network.keepers[vent], isNot(same(keeper)));
    expect(network.keepers[vent]!.code, '654321');

    // Offline QR has no code to reconnect with.
    final offline = LoopbackTransport.pair().$1;
    network.connect(vent, offline);
    expect(next.isConnected, isFalse);
    expect(endpoint.transport, same(offline));
    expect(network.keepers, isEmpty);
  });

  test('rejects wrong slots, stale callbacks and late arrivals', () {
    final network = _engine(monitor)..start(native: false);
    final wrong = LoopbackTransport.pair().$1;
    network.connect(vent, wrong);
    expect(wrong.isConnected, isFalse);
    final active = LoopbackTransport.pair().$1;
    network.connect(monitor, active);
    network.completePairing(active);
    expect(active.isConnected, isTrue);
    final stale = network.completePairing;
    network.dispose();
    final lateChannel = LoopbackTransport.pair().$1;
    stale(lateChannel);
    expect(lateChannel.isConnected, isFalse);
    expect(network.links, isEmpty);
  });

  testWidgets('native recovery keeps state until the device is forgotten', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(stationChannel, (_) async => null);
    final network = _engine(monitor)..start(native: true);
    await tester.pump();
    final station = network.station!;
    void event(String name, {int offset = 0}) => station.handle({
      'epoch': station.epoch + offset,
      'role': 'monitor',
      'event': name,
      'value': '',
    });

    event('up', offset: -1);
    expect(network.links, isEmpty);
    event('up');
    final endpoint = network.links[monitor]!;
    final old = endpoint.transport;
    event('down');
    event('up');
    expect(old.isConnected, isFalse);
    expect(network.links[monitor], same(endpoint));
    expect(endpoint.transport.isConnected, isTrue);
    event('unpaired');
    expect(endpoint.disposed, isTrue);
    network.dispose();
    await tester.pump();
    messenger.setMockMethodCallHandler(stationChannel, null);
  });
}
