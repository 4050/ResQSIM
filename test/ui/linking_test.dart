import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/signal_codec.dart';
import 'package:resqsim/main.dart';

import '../link/fakes.dart';

const _frame = Duration(milliseconds: 16);
const _scan = Duration(milliseconds: 300);

var _now = Duration.zero;

/// One app wired to fakes. [peerEnd] stands in for the other iPad.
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
  final camera = FakeCamera();

  /// What the camera "sees"; null means no code in the frame.
  String? seen;

  LinkFactories get factories =>
      LinkFactories(connector: () => connector, camera: () => camera, decode: (int w, int h, Int32List argb) => seen);
}

Future<void> _wait(WidgetTester tester, Duration d) async {
  _now += d;
  await tester.pump(d);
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
}

/// Unmounts the app and lets pending timers run out.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  testWidgets('instructor scans the monitor code, shows its reply and sends the patient state', (tester) async {
    final rig = _Rig();
    await _start(tester, rig, 'instructor');

    expect((tester.widget(find.byKey(const Key('linkStatus.monitor'))) as Text).data, strings.linkNotConnected);
    expect(find.text(strings.comingLater), findsOneWidget);

    await tester.tap(find.byKey(const Key('connect.monitor')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(rig.camera.started, isTrue);
    expect(find.byKey(const Key('fakeCameraPreview')), findsOneWidget);
    expect(find.text(strings.pairingScanOffer(LinkRole.monitor)), findsOneWidget);

    rig.seen = fakeCode(SignalType.offer, LinkRole.monitor);
    await _wait(tester, _scan);
    await tester.pump(_frame);
    expect(rig.connector.calls, ['answer:instructor']);
    expect(find.byKey(const Key('qrCode')), findsOneWidget);
    expect(find.text(strings.pairingShowAnswer(LinkRole.monitor)), findsOneWidget);

    final received = <LinkMessage>[];
    rig.peerEnd.messages.listen((m) => received.add(LinkMessage.decode(m)));
    rig.connector.linkUp();
    await tester.pump(_frame);
    rig.peerEnd.send(const HelloMessage(role: LinkRole.monitor).encode());
    await tester.pump(_frame);
    await tester.pump(_frame);

    expect(find.byKey(const Key('qrCode')), findsNothing);
    expect((tester.widget(find.byKey(const Key('linkStatus.monitor'))) as Text).data, strings.linkConnected);
    expect(received.whereType<StateMessage>(), isNotEmpty);
    expect(rig.camera.stopped, isTrue);

    await _finish(tester);
  });

  testWidgets('a wrong code keeps the instructor scanning', (tester) async {
    final rig = _Rig();
    await _start(tester, rig, 'instructor');
    await tester.tap(find.byKey(const Key('connect.monitor')));
    await tester.pump(_frame);
    await tester.pump(_frame);

    rig.seen = 'https://example.com';
    await _wait(tester, _scan);
    expect(rig.connector.calls, isEmpty);
    expect(find.text(strings.pairingWrongCode), findsOneWidget);
    expect(find.byKey(const Key('cancelPairing')), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancelPairing')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('fakeCameraPreview')), findsNothing);
    await _finish(tester);
  });

  testWidgets('monitor shows its code, scans the instructor reply and follows its state', (tester) async {
    final rig = _Rig();
    await _start(tester, rig, 'monitor');
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('panelCorner')));
      await _wait(tester, const Duration(milliseconds: 100));
    }

    await tester.tap(find.byKey(const Key('connectToInstructor')));
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(rig.connector.calls, ['offer:monitor']);
    expect(find.byKey(const Key('qrCode')), findsOneWidget);
    expect(find.text(strings.pairingShowOffer), findsOneWidget);

    await tester.tap(find.byKey(const Key('scanAnswer')));
    await tester.pump(_frame);
    rig.seen = fakeCode(SignalType.answer, LinkRole.instructor);
    await _wait(tester, _scan);
    await tester.pump(_frame);
    expect(rig.connector.calls, contains('accept:instructor'));

    final received = <LinkMessage>[];
    rig.peerEnd.messages.listen((m) => received.add(LinkMessage.decode(m)));
    rig.connector.linkUp();
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(received.whereType<HelloMessage>().single.role, LinkRole.monitor);
    expect(find.byKey(const Key('qrCode')), findsNothing);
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

    // The panel now only offers to disconnect.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('panelCorner')));
      await _wait(tester, const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('controlledByInstructor')), findsOneWidget);

    await tester.tap(find.byKey(const Key('disconnect')));
    await tester.pump(_frame);
    expect(find.byKey(const Key('controlledByInstructor')), findsNothing);
    expect(find.byKey(const Key('connectToInstructor')), findsOneWidget);

    await _finish(tester);
  });

  testWidgets('without WebRTC the instructor shows that linking is unavailable', (tester) async {
    _now = Duration.zero;
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ResQSimApp(
        link: LinkFactories(connector: () => null, camera: () => null),
      ),
    );
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('role.instructor')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('connect.monitor')));
    await tester.pump(_frame);
    expect((tester.widget(find.byKey(const Key('linkStatus.monitor'))) as Text).data, strings.pairingUnsupported);
    await _finish(tester);
  });
}
