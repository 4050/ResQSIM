import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim_waveforms/resqsim_waveforms.dart';

void main() {
  test('profiles preserve peak, cycle length and apnea while changing shape', () {
    for (final profile in CapnoProfile.values) {
      final generator = CapnoGenerator(respRate: 60, etco2: 45)..profile = profile;
      final samples = <double>[];
      generator.generate(500, samples.add);
      expect(samples.reduce(math.max), closeTo(45, .01));
      expect(samples.reduce(math.min), closeTo(profile == CapnoProfile.rebreathing ? 7.2 : 0, .01));
      for (var i = 0; i < 250; i++) {
        expect(samples[i], closeTo(samples[i + 250], 1e-8));
      }
      generator.respRate = 0;
      generator.generate(10, (value) => expect(value, 0));
    }
    expect(capnoShape(.10, CapnoProfile.sharkFin), lessThan(capnoShape(.10)));
    expect(capnoShape(.36, CapnoProfile.cleft), lessThan(capnoShape(.30, CapnoProfile.cleft)));
  });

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

    for (final rr in [1.0, 12.0]) {
      test('apnoea interrupts RR $rr immediately and recovery starts a fresh breath', () {
        final g = CapnoGenerator(respRate: rr);
        var last = 0.0;
        g.generate(g.sampleRate, (v) => last = v);
        expect(last, greaterThan(0));

        g.respRate = 0;
        var peak = 0.0;
        g.generate(g.sampleRate, (v) => peak = math.max(peak, v));
        expect(peak, 0);

        g.respRate = 16;
        final samples = <double>[];
        g.generate(g.sampleRate * 4, samples.add);
        final expected = <double>[];
        CapnoGenerator(respRate: 16).generate(samples.length, expected.add);
        expect(samples, expected);
      });
    }

    test('a rate climbing from 0 is followed by the breaths', () {
      // 0 to 16 in [seconds], updated on every display frame.
      for (final seconds in [5, 30, 120]) {
        final g = CapnoGenerator(sampleRate: 300, respRate: 0);
        void run(int from, int to) {
          for (var frame = from * 60; frame < to * 60; frame++) {
            g.respRate = math.min(16, 16 * frame / 60 / seconds);
            g.generate(5, (_) {});
          }
        }

        run(0, seconds);
        expect(breaths(g, 60), closeTo(16, 1), reason: 'over $seconds s');
      }
    });

    test('a faster rate does not break the plateau', () {
      final g = CapnoGenerator(respRate: 6, etco2: 40);
      double? last;
      var step = 0.0;
      void check(double v) {
        if (last != null) step = math.max(step, (v - last!).abs());
        last = v;
      }

      g.generate(g.sampleRate * 3, check);
      g.respRate = 30;
      g.generate(g.sampleRate * 10, check);
      expect(step, lessThan(4));
    });

    test('rate is clamped to 0..60', () {
      final g = CapnoGenerator(respRate: 100);
      expect(g.respRate, 60);
      g.respRate = -5;
      expect(g.respRate, 0);
    });
  });
}
