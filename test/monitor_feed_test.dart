import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/state/monitor_feed.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

void main() {
  test('irregular frames preserve all six signals across a pause', () {
    final vitals = VitalSigns.initial();
    List<List<double>> run(List<int> frames) {
      final monitor = MonitorFeed();
      addTearDown(monitor.dispose);
      final vent = Ventilator();
      final channels = List.generate(6, (_) => <double>[]);
      void collect(VentSample sample) {
        channels[3].add(sample.pressure);
        channels[4].add(sample.flow);
        channels[5].add(sample.volume);
      }

      for (final micros in frames) {
        final delta = Duration(microseconds: micros);
        monitor.generate(delta, vitals);
        vent.advance(delta, onSample: collect);
        vent.pause();
        vent.advance(const Duration(seconds: 2), onSample: collect);
        vent.resume();
      }
      for (final (i, buffer) in [monitor.ecg, monitor.pleth, monitor.co2].indexed) {
        expect(buffer.writeIndex, 250);
        channels[i].addAll(buffer.values.take(buffer.writeIndex));
      }
      expect(channels[3], hasLength(125));
      return channels;
    }

    expect(run([3999, 1, 17003, 724997, 254000]), equals(run([1000000])));
  });

  test('reset discards fractional ventilator samples', () {
    final vent = Ventilator();
    final samples = <VentSample>[];
    vent.advance(const Duration(microseconds: 7999));
    vent.reset();
    vent.advance(const Duration(microseconds: 1), onSample: samples.add);
    expect(samples, isEmpty);
    vent.advance(const Duration(microseconds: 7999), onSample: samples.add);
    expect(samples, hasLength(1));
  });
  test('monitor retains every sample across refresh rates and sweep wraparound', () {
    final vitals = VitalSigns.initial();
    MonitorFeed run(int fps) {
      final feed = MonitorFeed();
      addTearDown(feed.dispose);
      var previous = 0;
      for (var i = 1; i <= fps * 10; i++) {
        final now = (i * 1e6 / fps).round();
        feed.generate(Duration(microseconds: now - previous), vitals);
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
