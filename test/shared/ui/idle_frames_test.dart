import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/engine/session_log.dart';
import 'package:resqsim/features/ventilator/ventilator_display.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim/shared/patient_display/monitor_screen.dart';
import 'package:resqsim/shared/ui/simulation_frames.dart';
import 'package:resqsim/state/monitor_feed.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/state/ventilator_controller.dart';

void main() {
  test('session log shares immutable snapshots until an insert or reset', () {
    final log = SessionLog();
    log.add(const LogEntry.note(Duration(seconds: 3), 'later'));
    final before = log.entries;
    expect(log.entries, same(before));
    log.add(const LogEntry.note(Duration.zero, 'earlier'));
    expect(log.entries.first.text, 'earlier');
    expect(before.single.text, 'later');
    expect(() => before.clear(), throwsUnsupportedError);
    log.clear();
    expect(log.entries, isEmpty);
  });

  testWidgets('hidden screens stop requesting frames and skip time away', (tester) async {
    final steps = <Duration>[];
    final driver = SimulationFrames(tester, (_, delta) => steps.add(delta), () {});
    driver.update(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(steps.last, const Duration(milliseconds: 20));
    driver.didChangeAppLifecycleState(AppLifecycleState.hidden);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(minutes: 1));
    expect(steps.length, 2);
    driver.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(steps.last, Duration.zero);
    driver.update(false);
    driver.didChangeAppLifecycleState(AppLifecycleState.hidden);
    driver.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(tester.binding.transientCallbackCount, 0);
    driver.dispose();
  });

  testWidgets('paused monitor still receives sensor changes and resumes without a time jump', (tester) async {
    final patient = PatientController();
    final feed = MonitorFeed();
    addTearDown(patient.dispose);
    addTearDown(feed.dispose);
    await tester.binding.setSurfaceSize(const Size(1180, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MonitorScreen(controller: patient, feed: feed),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    final before = patient.elapsed;
    patient.togglePause();
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    patient.toggleFault(SignalFault.ecgOff);
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining(strings.sensorOff), findsWidgets);
    expect(patient.elapsed, before);
    patient.togglePause();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(patient.elapsed, before + const Duration(milliseconds: 20));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ventilator standby and pause independently stop the ticker', (tester) async {
    final vent = VentilatorController();
    addTearDown(vent.dispose);
    await tester.binding.setSurfaceSize(const Size(1180, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: VentilatorScreen(controller: vent),
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    final before = vent.elapsed;
    vent.setStandby(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.binding.transientCallbackCount, 0);
    vent.togglePause();
    vent.setStandby(false);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.binding.transientCallbackCount, 0);
    expect(vent.elapsed, before);
    vent.togglePause();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(vent.elapsed, before + const Duration(milliseconds: 20));
    await tester.pumpWidget(const SizedBox());
  });
}
