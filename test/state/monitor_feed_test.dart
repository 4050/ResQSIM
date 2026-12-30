import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/state/monitor_feed.dart';

void main() {
  test('generate fills all three traces at the sample rate', () {
    final feed = MonitorFeed(sampleRate: 100, sweepSeconds: 10);
    feed.generate(const Duration(milliseconds: 2500), VitalSigns.initial());
    expect(feed.ecg.writeIndex, 250);
    expect(feed.pleth.writeIndex, 250);
    expect(feed.co2.writeIndex, 250);
  });

  test('fractional frames carry over without losing samples', () {
    final feed = MonitorFeed(sampleRate: 250);
    for (var i = 0; i < 60; i++) {
      feed.generate(Duration(microseconds: (i + 1) * 1000000 ~/ 60 - i * 1000000 ~/ 60), VitalSigns.initial());
    }
    expect(feed.ecg.writeIndex, 250);
  });

  test('beats follow the heart rate in the vitals', () {
    final feed = MonitorFeed();
    var beats = 0;
    feed.onBeat = () => beats++;
    final v = VitalSigns.initial().copyWith(Vital.heartRate, 120);
    for (var i = 0; i < 30; i++) {
      feed.generate(const Duration(seconds: 1), v);
    }
    expect(beats, closeTo(60, 2));
  });

  test('CO2 trace reaches EtCO2 from the vitals', () {
    final feed = MonitorFeed(sweepSeconds: 20);
    feed.generate(const Duration(seconds: 15), VitalSigns.initial().copyWith(Vital.etco2, 45));
    final peak = feed.co2.values.reduce((a, b) => a > b ? a : b);
    expect(peak, closeTo(45, 0.5));
  });
}
