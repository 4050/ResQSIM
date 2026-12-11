import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim/link/wifi.dart';
import 'package:resqsim/main.dart';

import '../link/wifi_fakes.dart';

const _frame = Duration(milliseconds: 16);
var _now = Duration.zero;

class _FailingNet extends FakeWifiNet {
  @override
  Future<LinkServer> serve({int port = linkPort}) async => throw StateError('port in use');
}

Future<void> _start(WidgetTester tester, String role, WifiNet net, Discovery discovery) async {
  _now = Duration.zero;
  tester.view.physicalSize = const Size(1366, 1024);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ResQSimApp(
      clock: () => _now,
      link: LinkFactories(connector: () => null, camera: () => null, wifi: () => net, discovery: () => discovery),
    ),
  );
  await tester.pump(_frame);
  await tester.tap(find.byKey(Key('role.$role')));
  await tester.pump(_frame);
  await tester.pump(_frame);
}

Future<void> _openPanel(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.tap(find.byKey(const Key('panelCorner')));
    _now += const Duration(milliseconds: 100);
    await tester.pump(const Duration(milliseconds: 100));
  }
}

String _text(WidgetTester tester, String key) => (tester.widget(find.byKey(Key(key))) as Text).data!;

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  testWidgets('instructor runs the server, shows its address and sees the monitor connect', (tester) async {
    final net = FakeWifiNet();
    final discovery = FakeDiscovery();
    await _start(tester, 'instructor', net, discovery);

    expect(_text(tester, 'thisTablet'), strings.thisTablet('192.168.1.20'));
    expect(_text(tester, 'linkStatus.monitor'), strings.linkWaiting);
    expect(discovery.advertised, (strings.wifiTabletName, linkPort));
    expect(find.byKey(const Key('connect.monitor')), findsNothing);

    final (instructorEnd, monitorEnd) = LoopbackTransport.pair();
    final remote = RemotePatient(monitorEnd);
    net.server.accept(instructorEnd);
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkConnected);
    expect(remote.hasState, isTrue);

    instructorEnd.setLinkUp(false);
    await tester.pump(_frame);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkWaiting);

    remote.dispose();
    await _finish(tester);
    expect(net.server.closed, isTrue);
  });

  testWidgets('instructor shows when the server cannot start', (tester) async {
    await _start(tester, 'instructor', _FailingNet(), FakeDiscovery());
    expect(_text(tester, 'thisTablet'), strings.wifiServerFailed);
    await _finish(tester);
  });

  testWidgets('monitor finds the instructor on Wi-Fi, connects and follows its state', (tester) async {
    final net = FakeWifiNet();
    final discovery = FakeDiscovery();
    await _start(tester, 'monitor', net, discovery);
    await _openPanel(tester);

    await tester.tap(find.byKey(const Key('connectToInstructor')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('wifiNoneFound')), findsOneWidget);

    discovery.found([const Endpoint('192.168.1.20', name: 'ResQSim instructor')]);
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('found.0')));
    await tester.pump(_frame);
    await tester.pump(_frame);

    expect(find.byKey(const Key('found.0')), findsNothing);
    expect(net.serverEnds.single.$1, const Endpoint('192.168.1.20'));
    expect(find.byKey(const Key('linkBadge')), findsOneWidget);

    final instructorEnd = net.serverEnds.single.$2;
    instructorEnd.send(
      StateMessage(
        seq: 1,
        vitals: VitalSigns.initial().copyWith(Vital.heartRate, 140),
        paused: false,
        elapsed: const Duration(seconds: 3),
      ).encode(),
    );
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(find.text('140'), findsWidgets);
    expect(LinkMessage.decode(net.deviceEnds.single.sent.first), isA<HelloMessage>());

    // Wi-Fi drops: the monitor reconnects by itself.
    instructorEnd.setLinkUp(false);
    await tester.pump(_frame);
    await tester.pump(const Duration(seconds: 3));
    expect(net.serverEnds, hasLength(2));

    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('disconnect')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('linkBadge')), findsNothing);
    await _finish(tester);
  });

  testWidgets('monitor can connect by typing the address', (tester) async {
    final net = FakeWifiNet();
    await _start(tester, 'monitor', net, FakeDiscovery());
    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('connectToInstructor')));
    await tester.pump(_frame);

    await tester.enterText(find.byKey(const Key('wifiAddress')), 'not an address');
    await tester.tap(find.byKey(const Key('wifiConnect')));
    await tester.pump(_frame);
    expect(find.text(strings.wifiBadAddress), findsOneWidget);
    expect(net.serverEnds, isEmpty);

    await tester.enterText(find.byKey(const Key('wifiAddress')), '10.0.0.5');
    await tester.tap(find.byKey(const Key('wifiConnect')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(net.serverEnds.single.$1, const Endpoint('10.0.0.5'));
    await _finish(tester);
  });

  testWidgets('cancel closes the search', (tester) async {
    final discovery = FakeDiscovery();
    await _start(tester, 'monitor', FakeWifiNet(), discovery);
    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('connectToInstructor')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('cancelWifi')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('wifiAddress')), findsNothing);
    expect(discovery.stopped, isTrue);
    await _finish(tester);
  });
}
