import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim/link/code_pairing.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/signal_codec.dart';
import 'package:resqsim/engine/ventilator.dart';
import 'package:resqsim/main.dart';
import 'package:resqsim/ui/code_pairing_screen.dart';

import '../link/fakes.dart';

const _frame = Duration(milliseconds: 16);

var _now = Duration.zero;

/// One app wired to fakes. [peerEnd] stands in for the other iPad's data
/// channel, [hub] for the internet relay.
class _Rig {
  _Rig() {
    final (a, b) = LoopbackTransport.pair();
    myEnd = a;
    peerEnd = b;
    connector = FakeConnector(myEnd);
  }

  late final LoopbackTransport myEnd;
  late final LoopbackTransport peerEnd;
  late final FakeConnector connector;
  final hub = FakeRelayHub();
  FakeRelay? appRelay;

  LinkFactories get factories => LinkFactories(connector: () => connector, relay: () => appRelay = hub.channel());
}

Future<void> _start(WidgetTester tester, _Rig rig, String role) async {
  _now = Duration.zero;
  tester.view.physicalSize = const Size(1366, 1024);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ResQSimApp(clock: () => _now, link: rig.factories));
  await tester.pump(_frame);
  await tester.tap(find.byKey(Key('role.$role')));
  await tester.pump(_frame);
  if (role == 'instructor') {
    await tester.tap(find.byKey(const Key('nav.devices')));
    await tester.pump(_frame);
  }
}

Future<void> _openPanel(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.tap(find.byKey(const Key('panelCorner')));
    _now += const Duration(milliseconds: 100);
    await tester.pump(const Duration(milliseconds: 100));
  }
}

String _text(WidgetTester tester, String key) => (tester.widget(find.byKey(Key(key))) as Text).data!;

/// Unmounts the app and lets pending timers run out.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  for (final role in ['monitor', 'ventilator']) {
    testWidgets('$role can wait for the instructor then start standalone', (tester) async {
      final rig = _Rig();
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final factories = LinkFactories(
        stationOnLaunch: true,
        connector: () => rig.connector,
        relay: () => rig.appRelay = rig.hub.channel(),
      );
      await tester.pumpWidget(ResQSimApp(clock: () => _now, link: factories));
      await tester.tap(find.byKey(Key('role.$role')));
      await tester.pump(_frame);
      await tester.pump(_frame);
      expect(find.textContaining(strings.stationHint), findsOneWidget);
      expect(rig.appRelay!.id, startsWith('resqsim-station-v1-'));
      await tester.tap(find.text(strings.standalone));
      await tester.pump(_frame);
      expect(rig.appRelay!.closed, isTrue);
      expect(find.textContaining(strings.stationHint), findsNothing);
      await _finish(tester);
    });
  }

  testWidgets('instructor can type a device code after scanner cancellation', (tester) async {
    final rig = _Rig();
    await _start(tester, rig, 'instructor');
    final station = rig.hub.channel();
    await station.open('resqsim-station-v1-001234');
    station.messages.listen((m) {
      if (m.type == 'OFFER') station.send(m.src!, 'ANSWER', fakeCode(SignalType.answer, LinkRole.ventilator));
    });
    await tester.tap(find.byKey(const Key('scanDevice')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(find.text(strings.manualDevice), findsOneWidget);
    await tester.enterText(find.byKey(const Key('codeField')), '001234');
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(rig.connector.calls, ['offer:instructor', 'accept:ventilator']);
    rig.connector.linkUp();
    await tester.pump(_frame);
    await tester.pump(_frame);
    rig.peerEnd.send(const HelloMessage(role: LinkRole.ventilator).encode());
    await tester.pump(_frame);
    expect(_text(tester, 'linkStatus.ventilator'), strings.linkConnected);
    expect(find.byKey(const Key('device.monitor')), findsOneWidget);
    expect(find.byKey(const Key('device.ventilator')), findsOneWidget);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkNotConnected);
    station.close();
    await _finish(tester);
  });

  testWidgets('Stop pairing keeps the joined monitor and the instructor controls active', (tester) async {
    final hub = FakeRelayHub();
    final peers = <FakeConnector>[];
    final ends = <LoopbackTransport>[];
    final factories = LinkFactories(
      relay: hub.channel,
      connector: () {
        final (a, b) = LoopbackTransport.pair();
        ends.add(b);
        final peer = FakeConnector(a);
        peers.add(peer);
        return peer;
      },
    );
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ResQSimApp(link: factories));
    await tester.tap(find.byKey(const Key('role.instructor')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('nav.devices')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('openRoom')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    final code = _text(tester, 'roomStatus').replaceAll(RegExp(r'\D'), '');
    expect(code, hasLength(6));
    expect(find.byKey(const Key('apply')), findsOneWidget);
    final sender = hub.channel();
    await sender.open('monitor');
    sender.send(instructorRelayId(code), 'OFFER', fakeCode(SignalType.offer, LinkRole.monitor));
    await tester.pump(_frame);
    peers.first.linkUp();
    await tester.pump(_frame);
    ends.first.send(const HelloMessage(role: LinkRole.monitor).encode());
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('closeRoom')));
    await tester.pump(_frame);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkConnected);
    expect(peers.last.calls, contains('close'));
    expect(ends.first.isConnected, isTrue);
    expect(find.byKey(const Key('openRoom')), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('instructor shows a code, a monitor uses it and gets the patient state', (tester) async {
    final rig = _Rig();
    await _start(tester, rig, 'instructor');
    expect(_text(tester, 'linkStatus.monitor'), strings.linkNotConnected);

    await tester.tap(find.byKey(const Key('connect.monitor')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    final shown = _text(tester, 'pairingCode');
    final code = CodePairing.normalize(shown)!;
    expect(shown, '${code.substring(0, 3)} ${code.substring(3)}');
    expect(find.text(strings.pairingShowCode(LinkRole.monitor)), findsOneWidget);

    // The monitor iPad sends its offer to that code through the relay.
    final monitorRelay = rig.hub.channel();
    await monitorRelay.open('monitor-1');
    final answers = <RelayMessage>[];
    monitorRelay.messages.listen(answers.add);
    monitorRelay.send(instructorRelayId(code), 'OFFER', fakeCode(SignalType.offer, LinkRole.monitor));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(rig.connector.calls, ['answer:instructor']);
    expect(answers.single.type, 'ANSWER');
    expect(Signal.decode(answers.single.payload!).role, LinkRole.instructor);

    final received = <LinkMessage>[];
    rig.peerEnd.messages.listen((m) => received.add(LinkMessage.decode(m)));
    rig.connector.linkUp();
    await tester.pump(_frame);
    rig.peerEnd.send(const HelloMessage(role: LinkRole.monitor).encode());
    await tester.pump(_frame);
    await tester.pump(_frame);

    expect(find.byKey(const Key('pairingCode')), findsNothing);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkConnected);
    expect(received.whereType<StateMessage>(), isNotEmpty);
    expect(rig.appRelay!.closed, isTrue);

    // The link drops: the instructor can pair again with the same code.
    rig.myEnd.setLinkUp(false);
    await tester.pump(_frame);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkLost);
    await tester.tap(find.byKey(const Key('reconnect.monitor')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(_text(tester, 'linkStatus.monitor'), strings.reconnectWaiting(spacedCode(code)));
    expect(rig.appRelay!.id, instructorRelayId(code));
    expect(rig.appRelay!.closed, isFalse);
    await tester.tap(find.byKey(const Key('cancelReconnect.monitor')));
    await tester.pump(_frame);
    expect(rig.appRelay!.closed, isTrue);
    expect(find.byKey(const Key('reconnect.monitor')), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('instructor without internet says so and can cancel', (tester) async {
    final rig = _Rig()..hub.reachable = false;
    await _start(tester, rig, 'instructor');
    await tester.tap(find.byKey(const Key('connect.monitor')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(_text(tester, 'pairingMessage'), strings.pairingNoInternet);
    expect(_text(tester, 'pairingDetail'), strings.errorDetail('Bad state: no internet'));
    expect(_text(tester, 'pairingLog'), startsWith(strings.pairingLogTitle));
    expect(_text(tester, 'pairingLog'), contains('relay: failed: Bad state: no internet'));
    expect(find.byKey(const Key('retryPairing')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cancelPairing')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('pairingMessage')), findsNothing);
    await _finish(tester);
  });

  testWidgets('monitor types the code and follows the instructor', (tester) async {
    final rig = _Rig();
    // The instructor tablet, already showing code 482913.
    final instructorRelay = rig.hub.channel();
    await instructorRelay.open(instructorRelayId('482913'));
    instructorRelay.messages.listen((m) {
      if (m.type == 'OFFER') instructorRelay.send(m.src!, 'ANSWER', fakeCode(SignalType.answer, LinkRole.instructor));
    });

    await _start(tester, rig, 'monitor');
    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('connectToInstructor')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(_text(tester, 'pairingMessage'), strings.pairingEnterCode);

    await tester.enterText(find.byKey(const Key('codeField')), '12');
    await tester.tap(find.byKey(const Key('submitCode')));
    await tester.pump(_frame);
    expect(find.text(strings.pairingCodeInvalid), findsOneWidget);

    // Six digits start the connection without tapping Connect.
    await tester.enterText(find.byKey(const Key('codeField')), '482 913');
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(rig.connector.calls, ['offer:monitor', 'accept:instructor']);

    final received = <LinkMessage>[];
    rig.peerEnd.messages.listen((m) => received.add(LinkMessage.decode(m)));
    rig.connector.linkUp();
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(received.whereType<HelloMessage>().first.role, LinkRole.monitor);
    expect(find.byKey(const Key('codeField')), findsNothing);
    expect(find.byKey(const Key('linkBadge')), findsOneWidget);

    rig.peerEnd.send(
      StateMessage(
        seq: 1,
        vitals: VitalSigns.initial().copyWith(Vital.heartRate, 140),
        paused: false,
        elapsed: const Duration(seconds: 5),
      ).encode(),
    );
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(find.text('140'), findsWidgets);

    await _openPanel(tester);
    expect(find.byKey(const Key('controlledByInstructor')), findsOneWidget);
    expect(find.byKey(const Key('reconnect')), findsNothing, reason: 'only after the link drops');

    // The link drops: Reconnect sends the request to the same code again.
    rig.peerEnd.setLinkUp(false);
    await tester.pump(_frame);
    expect(_text(tester, 'remoteStatus'), contains(strings.linkLost));
    expect(find.text('140'), findsWidgets, reason: 'the last state stays on screen');
    final firstRelay = rig.appRelay;
    await tester.tap(find.byKey(const Key('reconnect')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(_text(tester, 'remoteStatus'), contains(strings.reconnecting));
    expect(rig.appRelay, isNot(same(firstRelay)), reason: 'a fresh relay connection');
    expect(rig.appRelay!.sent.first.$1, instructorRelayId('482913'));
    await tester.tap(find.byKey(const Key('cancelReconnect')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('reconnect')), findsOneWidget);

    await tester.tap(find.byKey(const Key('disconnect')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('controlledByInstructor')), findsNothing);
    expect(find.byKey(const Key('connectToInstructor')), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('a wrong code on the monitor is reported', (tester) async {
    final rig = _Rig();
    await _start(tester, rig, 'monitor');
    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('connectToInstructor')));
    await tester.pump(_frame);
    await tester.enterText(find.byKey(const Key('codeField')), '000000');
    await tester.tap(find.byKey(const Key('submitCode')));
    await tester.pump(_frame);
    // The request is retried for the answer timeout, then given up.
    for (var s = 0; s < 16; s++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(_text(tester, 'pairingMessage'), strings.pairingCodeNotFound);
    await _finish(tester);
  });

  testWidgets('without WebRTC the instructor shows that linking is unavailable', (tester) async {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ResQSimApp(
        link: LinkFactories(connector: () => null, relay: () => null),
      ),
    );
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('role.instructor')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('nav.devices')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('connect.monitor')));
    await tester.pump(_frame);
    expect(_text(tester, 'linkStatus.monitor'), strings.pairingUnsupported);
    await _finish(tester);
  });

  testWidgets('instructor links a ventilator, sets its lung and sees its settings', (tester) async {
    final rig = _Rig();
    await _start(tester, rig, 'instructor');
    expect(_text(tester, 'linkStatus.ventilator'), strings.linkNotConnected);
    await tester.tap(find.byKey(const Key('connect.ventilator')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    final code = CodePairing.normalize(_text(tester, 'pairingCode'))!;
    expect(find.text(strings.pairingShowCode(LinkRole.ventilator)), findsOneWidget);

    // A monitor offer is not accepted on the ventilator's code.
    final other = rig.hub.channel();
    await other.open('device-1');
    other.send(instructorRelayId(code), 'OFFER', fakeCode(SignalType.offer, LinkRole.monitor));
    await tester.pump(_frame);
    expect(rig.connector.calls, isEmpty);

    other.send(instructorRelayId(code), 'OFFER', fakeCode(SignalType.offer, LinkRole.ventilator));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(rig.connector.calls, ['answer:instructor']);

    final received = <LinkMessage>[];
    rig.peerEnd.messages.listen((m) => received.add(LinkMessage.decode(m)));
    rig.connector.linkUp();
    await tester.pump(_frame);
    rig.peerEnd.send(const HelloMessage(role: LinkRole.ventilator).encode());
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(_text(tester, 'linkStatus.ventilator'), strings.linkConnected);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkNotConnected);
    await tester.tap(find.byKey(const Key('nav.ventilator')));
    await tester.pump(_frame);
    expect(_text(tester, 'vent.settings'), strings.ventWaiting);
    expect(received.whereType<LungMessage>().last.lung, Lung.initial());

    // The ventilator reports; the instructor shows the mode and settings.
    rig.peerEnd.send(
      VentStatusMessage(seq: 1, settings: VentSettings.initial().withValue(VentSetting.rate, 20)).encode(),
    );
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(_text(tester, 'vent.settings'), contains(strings.ventModeName(VentMode.vcCmv)));
    expect(_text(tester, 'vent.settings'), contains('${strings.ventSettingName(VentSetting.rate)} 20'));
    expect(_text(tester, 'vent.readings'), contains(strings.noValue));

    // Lung + on the instructor goes to the ventilator.
    await tester.tap(find.byKey(const Key('lung.plus.compliance')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(received.whereType<LungMessage>().last.lung.compliance, Lung.initial().compliance + 1);

    rig.myEnd.setLinkUp(false);
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('nav.devices')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('reconnect.ventilator')), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('one instructor drives a monitor and a ventilator at the same time', (tester) async {
    // Each pairing gets its own connection, like two real iPads.
    final hub = FakeRelayHub();
    final ends = <LinkRole, LoopbackTransport>{};
    final connectors = <LinkRole, FakeConnector>{};
    final peers = <LinkRole, LoopbackTransport>{};
    var next = LinkRole.monitor;
    final factories = LinkFactories(
      connector: () {
        final (a, b) = LoopbackTransport.pair();
        ends[next] = a;
        peers[next] = b;
        return connectors[next] = FakeConnector(a);
      },
      relay: hub.channel,
    );
    _now = Duration.zero;
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ResQSimApp(clock: () => _now, link: factories));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('role.instructor')));
    await tester.pump(_frame);

    final received = <LinkRole, List<LinkMessage>>{LinkRole.monitor: [], LinkRole.ventilator: []};
    Future<void> link(LinkRole role) async {
      next = role;
      await tester.tap(find.byKey(Key('connect.${role.name}')));
      await tester.pump(_frame);
      await tester.pump(_frame);
      final code = CodePairing.normalize(_text(tester, 'pairingCode'))!;
      final device = hub.channel();
      await device.open('device-${role.name}');
      device.send(instructorRelayId(code), 'OFFER', fakeCode(SignalType.offer, role));
      await tester.pump(_frame);
      await tester.pump(_frame);
      peers[role]!.messages.listen((m) => received[role]!.add(LinkMessage.decode(m)));
      connectors[role]!.linkUp();
      await tester.pump(_frame);
      peers[role]!.send(HelloMessage(role: role).encode());
      await tester.pump(_frame);
      await tester.pump(_frame);
    }

    await link(LinkRole.monitor);
    await link(LinkRole.ventilator);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkConnected);
    expect(_text(tester, 'linkStatus.ventilator'), strings.linkConnected);
    expect(received[LinkRole.monitor]!.whereType<StateMessage>(), isNotEmpty);
    expect(received[LinkRole.ventilator]!.whereType<LungMessage>(), isNotEmpty);
    expect(received[LinkRole.monitor]!.whereType<LungMessage>(), isEmpty);
    expect(received[LinkRole.ventilator]!.whereType<StateMessage>(), isEmpty);

    // Pause on the instructor reaches both devices.
    await tester.tap(find.byKey(const Key('pause')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(received[LinkRole.monitor]!.whereType<StateMessage>().last.paused, isTrue);
    expect(received[LinkRole.ventilator]!.whereType<LungMessage>().last.paused, isTrue);

    // Lung goes to the ventilator; the monitor stays linked.
    await tester.tap(find.byKey(const Key('lung.plus.resistance')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(received[LinkRole.ventilator]!.whereType<LungMessage>().last.lung.resistance, Lung.initial().resistance + 1);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkConnected);

    // Losing one device does not touch the other.
    ends[LinkRole.ventilator]!.setLinkUp(false);
    await tester.pump(_frame);
    expect(find.byKey(const Key('reconnect.ventilator')), findsOneWidget);
    expect(_text(tester, 'linkStatus.monitor'), strings.linkConnected);
    await _finish(tester);
  });

  testWidgets('ventilator links to the instructor and follows its lung and pause', (tester) async {
    final rig = _Rig();
    final instructorRelay = rig.hub.channel();
    await instructorRelay.open(instructorRelayId('482913'));
    instructorRelay.messages.listen((m) {
      if (m.type == 'OFFER') instructorRelay.send(m.src!, 'ANSWER', fakeCode(SignalType.answer, LinkRole.instructor));
    });

    await _start(tester, rig, 'ventilator');
    await _openPanel(tester);
    expect(find.byKey(const Key('vent.pause')), findsOneWidget);
    await tester.tap(find.byKey(const Key('connectToInstructor')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    await tester.enterText(find.byKey(const Key('codeField')), '482913');
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(rig.connector.calls, ['offer:ventilator', 'accept:instructor']);

    final received = <LinkMessage>[];
    rig.peerEnd.messages.listen((m) => received.add(LinkMessage.decode(m)));
    rig.connector.linkUp();
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(received.whereType<HelloMessage>().first.role, LinkRole.ventilator);
    expect(received.whereType<VentStatusMessage>(), isNotEmpty);

    rig.peerEnd.send(
      const LungMessage(seq: 1, lung: Lung(compliance: 20, resistance: 25), paused: true, session: 0).encode(),
    );
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(find.text(strings.paused), findsOneWidget);

    await _openPanel(tester);
    expect(find.byKey(const Key('controlledByInstructor')), findsOneWidget);
    expect(_text(tester, 'lung.fromInstructor'), strings.lungFromInstructor(20, 25, '0.50'));
    expect(find.byKey(const Key('vent.pause')), findsNothing, reason: 'the instructor pauses');
    expect(find.byKey(const Key('lung.plus.compliance')), findsNothing);

    rig.peerEnd.setLinkUp(false);
    await tester.pump(_frame);
    expect(find.byKey(const Key('reconnect')), findsOneWidget);
    await tester.tap(find.byKey(const Key('disconnect')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('connectToInstructor')), findsOneWidget);
    expect(find.byKey(const Key('vent.pause')), findsOneWidget);
    await _finish(tester);
  });
}
