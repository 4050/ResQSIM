import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/waveforms.dart';

void main() {
  test('пик R около 1 мВ и в момент rPeakTime', () {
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

  test('в конце длинного цикла изолиния', () {
    expect(sinusBeat(0.95, 1.0).abs(), lessThan(0.02));
  });

  test('число комплексов соответствует ЧСС', () {
    for (final bpm in [40.0, 75.0, 120.0, 180.0]) {
      final gen = VitalsGenerator(heartRate: bpm);
      var beats = 0;
      gen.onBeat = () => beats++;
      gen.generate(gen.sampleRate * 60, (_, _) {});
      expect(beats, closeTo(bpm, 1.5), reason: 'ЧСС $bpm');
    }
  });

  test('новая ЧСС применяется без пропуска комплексов', () {
    final gen = VitalsGenerator(heartRate: 60);
    var beats = 0;
    gen.onBeat = () => beats++;
    gen.generate(gen.sampleRate * 30, (_, _) {});
    gen.heartRate = 120;
    gen.generate(gen.sampleRate * 30, (_, _) {});
    expect(beats, closeTo(30 + 60, 2));
  });

  test('пульсовая волна идёт после R и в пределах 0..1.5', () {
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
}
