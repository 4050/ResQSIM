import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim_waveforms/resqsim_waveforms.dart';

/// Samples in one 60 Hz [frame], without accumulating a rounding error.
int sampleCount(VitalsGenerator gen, int frame) => (frame + 1) * gen.sampleRate ~/ 60 - frame * gen.sampleRate ~/ 60;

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

  test('a heart rate climbing from 0 is followed by the beats', () {
    final gen = VitalsGenerator(heartRate: 0);
    final beats = <double>[];
    var t = 0.0;
    gen.onBeat = () => beats.add(t);
    // 0 to 110 in 30 s, updated on every frame, then steady.
    for (var frame = 0; frame < 60 * 60; frame++) {
      t = frame / 60;
      gen.heartRate = t < 30 ? 110 * t / 30 : 110;
      gen.generate(sampleCount(gen, frame), (_, _) {});
    }
    for (var i = 1; i < beats.length; i++) {
      expect(beats[i] - beats[i - 1], lessThan(5), reason: 'gap after ${beats[i - 1]} s');
    }
    expect(beats.where((b) => b >= 30).length, closeTo(55, 2));
  });

  test('beats return at once after a slow fall to 0', () {
    final gen = VitalsGenerator(heartRate: 75);
    for (var second = 0; second <= 120; second++) {
      gen.heartRate = 75 * (1 - second / 120);
      gen.generate(gen.sampleRate, (_, _) {});
    }
    var beats = 0;
    gen.onBeat = () => beats++;
    gen.heartRate = 75;
    gen.generate(gen.sampleRate * 2, (_, _) {});
    expect(beats, greaterThanOrEqualTo(2));
  });

  test('the T wave is not cut off at high rates', () {
    // Steps between samples 1 ms apart; the steepest real slope is the QRS.
    double steepest(double hr, {required bool aroundCycleEnd}) {
      final gen = VitalsGenerator(sampleRate: 1000, heartRate: hr);
      final samples = <double>[];
      gen.generate(5000, (e, _) => samples.add(e));
      final cycle = 60000 / hr;
      var max = 0.0;
      for (var i = 1000; i < samples.length; i++) {
        final phase = i % cycle;
        final nearEnd = phase < 4 || phase > cycle - 4;
        if (nearEnd != aroundCycleEnd) continue;
        final step = (samples[i] - samples[i - 1]).abs();
        if (step > max) max = step;
      }
      return max;
    }

    for (final hr in [75.0, 140.0, 150.0, 180.0, 200.0]) {
      expect(steepest(hr, aroundCycleEnd: true), lessThan(0.02), reason: 'HR $hr');
    }
    // S wave and baseline meet here, but still without a jump beyond the QRS.
    expect(steepest(250, aroundCycleEnd: true), lessThan(steepest(250, aroundCycleEnd: false)));
  });
}
