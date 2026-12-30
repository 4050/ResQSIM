import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/shared/patient_display/cuff.dart';
import 'package:resqsim/state/monitor_feed.dart';

void main() {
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
