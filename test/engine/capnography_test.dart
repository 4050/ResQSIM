import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/capnography.dart';

void main() {
  group('capnoShape', () {
    test('starts at baseline, reaches 1.0 at end of plateau, returns to baseline', () {
      expect(capnoShape(0), closeTo(0, 1e-9));
      expect(capnoShape(0.5), inInclusiveRange(0.9, 1.0));
      expect(capnoShape(0.599), closeTo(1.0, 0.01));
      expect(capnoShape(0.8), 0);
      expect(capnoShape(0.99), 0);
    });

    test('stays within 0..1 and plateau rises monotonically', () {
      var prev = 0.0;
      for (var p = 0.06; p < 0.6; p += 0.01) {
        final v = capnoShape(p);
        expect(v, greaterThanOrEqualTo(prev - 1e-9));
        prev = v;
      }
      for (var p = 0.0; p < 1.0; p += 0.001) {
        expect(capnoShape(p), inInclusiveRange(0, 1));
      }
    });

    test('repeats every cycle', () {
      expect(capnoShape(1.3), closeTo(capnoShape(0.3), 1e-9));
    });
  });

  group('CapnoGenerator', () {
    int breaths(CapnoGenerator g, int seconds) {
      var count = 0;
      var prev = 0.0;
      g.generate(g.sampleRate * seconds, (v) {
        if (prev < g.etco2 / 2 && v >= g.etco2 / 2) count++;
        prev = v;
      });
      return count;
    }

    test('breath count matches respiratory rate', () {
      for (final rr in [8.0, 14.0, 30.0]) {
        final g = CapnoGenerator(respRate: rr);
        expect(breaths(g, 60), closeTo(rr, 1), reason: 'RR $rr');
      }
    });

    test('peak equals EtCO2', () {
      final g = CapnoGenerator(respRate: 12, etco2: 45);
      var peak = 0.0;
      g.generate(g.sampleRate * 10, (v) => peak = v > peak ? v : peak);
      expect(peak, closeTo(45, 0.5));
    });

    test('apnoea gives a flat baseline and breathing restarts', () {
      final g = CapnoGenerator(respRate: 0);
      var max = 0.0;
      g.generate(g.sampleRate * 10, (v) => max = v > max ? v : max);
      expect(max, 0);

      g.respRate = 12;
      expect(breaths(g, 60), closeTo(12, 1));
    });

    test('rate is clamped to 0..60', () {
      final g = CapnoGenerator(respRate: 100);
      expect(g.respRate, 60);
      g.respRate = -5;
      expect(g.respRate, 0);
    });
  });
}
