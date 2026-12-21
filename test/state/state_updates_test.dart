import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim/shared/patient_display/monitor_screen.dart';
import 'package:resqsim/shared/ui/display_style.dart';
import 'package:resqsim/shared/ui/selected_builder.dart';
import 'package:resqsim/state/monitor_feed.dart';
import 'package:resqsim/state/patient_controller.dart';

void main() {
  test('transition snapshots expire on time, target, undo and reset', () {
    final p = Patient();
    p.setTarget(Vital.heartRate, 125, over: const Duration(seconds: 5));
    p.setTarget(Vital.spo2, 88, over: const Duration(seconds: 5));
    p.advance(const Duration(seconds: 1));
    final first = p.vitals;
    expect(p.vitals, same(first));
    expect(first[Vital.heartRate], 85);
    expect(first[Vital.spo2], 96);
    final restore = p.captureTrajectory();
    p.setTarget(Vital.heartRate, 60);
    expect(p.vitals[Vital.heartRate], 60);
    p.advance(const Duration(seconds: 1));
    expect(p.vitals[Vital.spo2], 94);
    restore();
    expect(p.vitals[Vital.heartRate], 95);
    expect(first[Vital.heartRate], 85);
    p.reset();
    expect(p.vitals, VitalSigns.initial());
  });

  test('idle panel refreshes each second while other listeners keep full cadence', () {
    final c = PatientController();
    addTearDown(c.dispose);
    var notifications = 0;
    var updates = 0;
    var previous = c.panelState;
    c.addListener(() {
      notifications++;
      if (previous != c.panelState) updates++;
      previous = c.panelState;
    });
    const tick = Duration(milliseconds: 250);
    for (var i = 0; i < 40; i++) {
      c.advance(tick);
    }
    expect(notifications, 40);
    expect(updates, 10);
    c.applyTargets({Vital.heartRate: 100}, const Duration(milliseconds: 500));
    c.advance(tick);
    c.advance(tick);
    expect(updates, 13);
    c.toggleFault(SignalFault.ecgOff);
    c.togglePause();
    c.addNote('note', c.elapsed);
    c.undoTargets('undo');
    c.reset();
    expect(updates, 18);
  });

  testWidgets('switching sources detaches the old listener', (tester) async {
    final a = ValueNotifier(1);
    final b = ValueNotifier(2);
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    final values = <int>[];
    Widget view(ValueNotifier<int> source) => SelectedBuilder(
      source: source,
      select: () => source.value,
      builder: (_, value) {
        values.add(value);
        return const SizedBox();
      },
    );
    await tester.pumpWidget(view(a));
    await tester.pumpWidget(view(b));
    a.value = 3;
    await tester.pump();
    b.value = 4;
    await tester.pump();
    expect(values, [1, 2, 4]);
    await tester.pumpWidget(const SizedBox());
    b.value = 5;
    expect(tester.takeException(), isNull);
  });

  testWidgets('heart rate changes preserve the saturation card and respect sensor state', (tester) async {
    final c = PatientController();
    final feed = MonitorFeed();
    addTearDown(c.dispose);
    addTearDown(feed.dispose);
    await tester.binding.setSurfaceSize(const Size(1180, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DisplayStyle(
          monitorMode: 'native',
          ventMode: 'native',
          select: (_) {},
          selectVent: (_) {},
          child: MonitorScreen(controller: c, feed: feed),
        ),
      ),
    );
    SignalCard card(String name) => tester.widget<SignalCard>(find.byKey(Key('native.$name')));
    final hr = card(strings.heartRate);
    final sat = card(strings.spo2);
    c.advance(const Duration(milliseconds: 250));
    await tester.pump();
    expect(card(strings.heartRate), same(hr));
    c.applyTargets({Vital.heartRate: 155}, Duration.zero);
    await tester.pump();
    expect(card(strings.heartRate).alarm, isTrue);
    expect(card(strings.spo2), same(sat));
    c.toggleFault(SignalFault.ecgOff);
    await tester.pump();
    expect(card(strings.heartRate).alarm, isFalse);
    c.toggleFault(SignalFault.ecgOff);
    await tester.pump();
    expect(card(strings.heartRate).alarm, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
