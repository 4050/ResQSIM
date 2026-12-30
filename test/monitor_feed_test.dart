import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/state/monitor_feed.dart';

void main() {
  test('monitor retains every sample across refresh rates and sweep wraparound', () {
    final vitals = VitalSigns.initial();
    MonitorFeed run(int fps) {
      final feed = MonitorFeed();
      addTearDown(feed.dispose);
      var previous = 0;
      for (var i = 1; i <= fps * 10; i++) {
        final now = (i * 1e6 / fps).round();
        feed.generate((now - previous) / 1e6, vitals);
        previous = now;
      }
      return feed;
    }

    final reference = run(1);
    for (final fps in [30, 60, 120]) {
      final feed = run(fps);
      for (final (actual, expected) in [
        (feed.ecg, reference.ecg),
        (feed.pleth, reference.pleth),
        (feed.co2, reference.co2),
      ]) {
        expect(actual.sweep, 1);
        expect(actual.writeIndex, 1000, reason: '$fps Hz');
        expect(actual.values, orderedEquals(expected.values), reason: '$fps Hz');
      }
    }
  });
}
