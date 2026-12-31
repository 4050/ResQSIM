import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/platform/platform.dart';
import 'package:resqsim/shared/patient_display/monitor_screen.dart';
import 'package:resqsim/shared/ui/display_style.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/shared/patient_display/cuff.dart';
import 'package:resqsim/state/monitor_feed.dart';

void main() {
  testWidgets('cuff audio follows measurement, pause, resume and disconnection', (tester) async {
    final audio = _Audio()..enableSound();
    final patient = PatientController();
    final feed = MonitorFeed();
    addTearDown(patient.dispose);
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
          child: MonitorScreen(controller: patient, feed: feed, browser: audio),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('measureBp')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(audio.starts, [Duration.zero]);
    patient.togglePause();
    expect(audio.stops, 1);
    await tester.pump(const Duration(seconds: 1));
    patient.togglePause();
    await tester.pump();
    expect(audio.starts.last, const Duration(milliseconds: 80));
    patient.toggleFault(SignalFault.cuffOff);
    expect(audio.stops, 2);
    await tester.pump();
    expect(audio.starts.length, 2);
    await tester.pumpWidget(const SizedBox());
  });

  test('Cuff samples only at completion, repeats and clears on session rewind', () {
    final c = Cuff();
    final initial = VitalSigns.initial();
    final next = initial.copyWith(Vital.systolic, 140);
    c.start(Duration.zero);
    c.update(const Duration(seconds: 7), initial);
    expect(c.reading, isNull);
    c.update(const Duration(seconds: 8), initial);
    expect(c.reading, '120/80');
    c.minutes = 1;
    c.update(const Duration(seconds: 67), next);
    expect(c.reading, '120/80');
    expect(c.busy, isFalse);
    c.update(const Duration(seconds: 68), next);
    expect(c.busy, isTrue);
    expect(c.position(const Duration(seconds: 68)), Duration.zero);
    expect(c.position(const Duration(seconds: 76)), isNull);
    c.update(const Duration(seconds: 76), next);
    expect(c.reading, '140/80');
    c.update(Duration.zero, initial);
    expect(c.reading, isNull);
    expect(c.minutes, 0);
  });
  test('Sweep duration changes buffer size without changing patient time', () {
    final feed = MonitorFeed();
    feed.generate(const Duration(seconds: 7), VitalSigns.initial());
    feed.setSweep(3);
    for (final b in [feed.ecg, feed.pleth, feed.co2]) {
      expect(b.filledOnce, isFalse);
      expect(b.length, 750);
    }
    feed.generate(const Duration(seconds: 3), VitalSigns.initial());
    expect(feed.ecg.filledOnce, isTrue);
    feed.dispose();
  });
}

class _Audio extends Browser {
  final starts = <Duration>[];
  int stops = 0;
  @override
  Future<void> playCuff(Duration offset) async => starts.add(offset);
  @override
  void stopCuff() => stops++;
}
