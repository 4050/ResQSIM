import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/waveforms.dart';

void main() {
  test('R peak is about 1 mV and at rPeakTime', () {
    var maxV = -1.0;
    var maxT = 0.0;
    for (var t = 0.0; t < 0.8; t += 0.001) {
      final v = sinusBeat(t, 0.8);
      if (v > maxV) {
        maxV = v;
        maxT = t;
      }
    }
    expect(maxV, closeTo(1.0, 0.05));
    expect(maxT, closeTo(rPeakTime, 0.005));
  });

  test('baseline at the end of a long cycle', () {
    expect(sinusBeat(0.95, 1.0).abs(), lessThan(0.02));
  });

  test('beat count matches heart rate', () {
    for (final bpm in [40.0, 75.0, 120.0, 180.0]) {
      final gen = VitalsGenerator(heartRate: bpm);
      var beats = 0;
      gen.onBeat = () => beats++;
      gen.generate(gen.sampleRate * 60, (_, _) {});
      expect(beats, closeTo(bpm, 1.5), reason: 'HR $bpm');
    }
  });

  test('new heart rate applies without dropping beats', () {
    final gen = VitalsGenerator(heartRate: 60);
    var beats = 0;
    gen.onBeat = () => beats++;
    gen.generate(gen.sampleRate * 30, (_, _) {});
    gen.heartRate = 120;
    gen.generate(gen.sampleRate * 30, (_, _) {});
    expect(beats, closeTo(30 + 60, 2));
  });

  test('pleth wave follows R and stays within 0..1.5', () {
    expect(plethPulse(0.0), lessThan(0.01));
    expect(plethPulse(0.1), lessThan(0.1));
    var peak = 0.0;
    for (var t = 0.0; t < 1.0; t += 0.001) {
      final v = plethPulse(t);
      expect(v, inInclusiveRange(0, 1.5));
      if (v > peak) peak = v;
    }
    expect(peak, greaterThan(0.9));
  });

  test('heart rate 0 gives a flat line and no beats', () {
    final gen = VitalsGenerator(heartRate: 0);
    var beats = 0;
    var maxAbs = 0.0;
    gen.onBeat = () => beats++;
    gen.generate(gen.sampleRate * 10, (e, p) {
      if (e.abs() > maxAbs) maxAbs = e.abs();
      if (p.abs() > maxAbs) maxAbs = p.abs();
    });
    expect(beats, 0);
    expect(maxAbs, 0);
  });

  test('beats restart after heart rate 0', () {
    final gen = VitalsGenerator(heartRate: 0);
    var beats = 0;
    gen.onBeat = () => beats++;
    gen.generate(gen.sampleRate * 5, (_, _) {});
    gen.heartRate = 60;
    gen.generate(gen.sampleRate * 30, (_, _) {});
    expect(beats, closeTo(30, 2));
  });

  test('heart rate is clamped to 0..250', () {
    final gen = VitalsGenerator(heartRate: 300);
    expect(gen.heartRate, 250);
    gen.heartRate = -10;
    expect(gen.heartRate, 0);
  });
}
