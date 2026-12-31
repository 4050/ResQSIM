import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

/// Runs [vent] for [seconds] and returns every sample.
List<VentSample> run(Ventilator vent, double seconds) {
  final samples = <VentSample>[];
  // Frame-sized steps, like the UI.
  final frames = (seconds * 60).round();
  for (var i = 0; i < frames; i++) {
    vent.advance(const Duration(microseconds: 16667), onSample: samples.add);
  }
  return samples;
}

void main() {
  test('constant inspiratory flow still changes turbine pitch as pressure builds', () {
    final vent = Ventilator();
    vent.advance(const Duration(milliseconds: 100));
    final early = vent.breathSound;
    final flow = vent.currentFlow;
    final pressure = vent.currentPressure;
    vent.advance(const Duration(milliseconds: 800));
    expect(vent.currentFlow, closeTo(flow, 1e-6));
    expect(vent.currentPressure, greaterThan(pressure));
    expect(vent.breathSound.speed, greaterThan(early.speed));
    vent.advance(const Duration(milliseconds: 200));
    final release = vent.breathSound;
    vent.advance(const Duration(milliseconds: 1200));
    expect(vent.breathSound.valve, lessThan(release.valve * .2));
    expect(vent.breathSound.motor, greaterThan(0));
  });

  test('motor and valve follow the simulated flow, including pauses and circuit loss', () {
    for (final mode in VentMode.values) {
      final vent = Ventilator(settings: VentSettings.initial().withMode(mode));
      vent.advance(const Duration(milliseconds: 100));
      final inhale = vent.breathSound;
      expect(inhale.motor, greaterThan(inhale.valve));
      vent.advance(const Duration(milliseconds: 950));
      final release = vent.breathSound;
      expect(release.valve, greaterThan(release.motor));
      expect(release.speed, lessThan(inhale.speed));
      vent.advance(const Duration(seconds: 2));
      expect(vent.breathSound.valve, lessThan(release.valve));
      vent.pause();
      expect(vent.breathSound, silentBreath);
      vent.resume();
      vent.lung = const Lung(compliance: 50, resistance: 10, leak: 100);
      vent.advance(const Duration(milliseconds: 50));
      expect(vent.currentFlow, 0);
      expect(vent.breathSound.valve, greaterThan(0));
      expect(vent.breathSound.motor, lessThan(inhale.motor));
    }
  });

  test('inspiratory hold stops the moving gas sound', () {
    final vent = Ventilator()..requestHold(BreathHold.inspiration);
    vent.advance(const Duration(milliseconds: 1100));
    expect(vent.holding, isTrue);
    expect(vent.breathSound, silentBreath);
  });

  group('VentSetting', () {
    test('normalize clamps to the limits and rounds to the step', () {
      expect(VentSetting.tidalVolume.normalize(10), 50);
      expect(VentSetting.tidalVolume.normalize(5000), 1500);
      expect(VentSetting.tidalVolume.normalize(503), 500);
      expect(VentSetting.inspTime.normalize(0.1 + 0.2), 0.3);
      expect(VentSetting.inspTime.normalize(1.04), 1.0);
      expect(VentSetting.fio2.normalize(10), 21);
    });

    test('tidal volume is used only in VC, inspiratory pressure only in PC', () {
      expect(VentSetting.tidalVolume.usedIn(VentMode.vcCmv), isTrue);
      expect(VentSetting.tidalVolume.usedIn(VentMode.pcCmv), isFalse);
      expect(VentSetting.inspPressure.usedIn(VentMode.pcCmv), isTrue);
      expect(VentSetting.inspPressure.usedIn(VentMode.vcCmv), isFalse);
      expect(VentSetting.peep.usedIn(VentMode.pcCmv), isTrue);
    });
  });

  group('VentSettings', () {
    test('initial settings', () {
      final s = VentSettings.initial();
      expect(s.mode, VentMode.vcCmv);
      expect(s[VentSetting.tidalVolume], 500);
      expect(s[VentSetting.rate], 14);
      expect(s[VentSetting.peep], 5);
    });

    test('cycle time, expiratory time and I:E', () {
      final s = VentSettings.initial().withValue(VentSetting.rate, 20).withValue(VentSetting.inspTime, 1.0);
      expect(s.cycleTime, 3);
      expect(s.expTime, 2);
      expect(s.ieRatio, 2);
    });

    test('inspiratory time never takes the whole cycle', () {
      final s = VentSettings.initial().withValue(VentSetting.rate, 60).withValue(VentSetting.inspTime, 3);
      expect(s.effectiveInspTime, closeTo(1 - VentSettings.minExpTime, 1e-9));
      expect(s.expTime, closeTo(VentSettings.minExpTime, 1e-9));
    });

    test('equality covers mode and values', () {
      final a = VentSettings.initial();
      expect(a, VentSettings.initial());
      expect(a.withMode(VentMode.pcCmv), isNot(a));
      expect(a.withValue(VentSetting.peep, 8), isNot(a));
    });
  });

  group('Lung', () {
    test('values are clamped and the time constant is R*C', () {
      final l = Lung.initial().withValue(LungParam.compliance, 1000);
      expect(l.compliance, LungParam.compliance.max);
      expect(Lung.initial().timeConstant, closeTo(0.5, 1e-9));
      expect(Lung.initial()[LungParam.resistance], 10);
    });
  });

  group('VC-CMV', () {
    test('pressures follow Paw = V/C + R*Flow + PEEP', () {
      // Vt 500 mL, Ti 1 s -> flow 0.5 L/s; C 50 mL/cmH2O, R 10.
      // Ppeak = 0.5/0.05 + 10*0.5 + 5 = 20; Pplat = 10 + 5 = 15.
      final vent = Ventilator();
      run(vent, 20);
      final m = vent.measurements!;
      expect(m.peakPressure, closeTo(20, 0.1));
      expect(m.plateauPressure, closeTo(15, 0.1));
      expect(m.exhaledVolume, closeTo(500, 2));
      expect(m.minuteVolume, closeTo(7.0, 0.05));
      expect(m.peep, 5);
      expect(m.autoPeep, closeTo(0, 0.05));
      expect(m.rate, 14);
    });

    test('mean pressure lies between PEEP and peak', () {
      final vent = Ventilator();
      run(vent, 10);
      final m = vent.measurements!;
      expect(m.meanPressure, greaterThan(m.peep));
      expect(m.meanPressure, lessThan(m.peakPressure));
    });

    test('lower compliance raises the plateau pressure', () {
      final vent = Ventilator(lung: const Lung(compliance: 25, resistance: 10));
      run(vent, 10);
      // Pplat = 0.5/0.025 + 5 = 25.
      expect(vent.measurements!.plateauPressure, closeTo(25, 0.1));
    });

    test('higher resistance raises peak but not plateau pressure', () {
      final vent = Ventilator(lung: const Lung(compliance: 50, resistance: 30));
      run(vent, 40); // steady state, including the small auto-PEEP
      final m = vent.measurements!;
      // Resistive part R * flow = 30 * 0.5 = 15 cmH2O; the elastic part
      // Pplat - total PEEP = Vt / C = 10 cmH2O does not change.
      expect(m.peakPressure - m.plateauPressure, closeTo(15, 0.1));
      expect(m.plateauPressure - m.totalPeep, closeTo(10, 0.1));
    });

    test('short expiration with a long time constant traps air (auto-PEEP)', () {
      final settings = VentSettings.initial().withValue(VentSetting.rate, 30).withValue(VentSetting.inspTime, 1.2);
      final vent = Ventilator(settings: settings, lung: const Lung(compliance: 50, resistance: 30));
      run(vent, 30);
      expect(vent.measurements!.autoPeep, greaterThan(2));
    });

    test('flow is positive in inspiration and negative in expiration', () {
      final vent = Ventilator();
      final s = run(vent, 60 / 14);
      expect(s[20].flow, closeTo(30, 0.5)); // 0.5 L/s = 30 L/min
      expect(s.map((e) => e.flow).reduce((a, b) => a < b ? a : b), lessThan(-10));
    });

    test('volume trace starts at zero each breath and reaches Vt', () {
      final vent = Ventilator();
      final s = run(vent, 2 * 60 / 14);
      final maxVol = s.map((e) => e.volume).reduce((a, b) => a > b ? a : b);
      expect(maxVol, closeTo(500, 3));
      expect(s.first.volume, lessThan(10));
    });
  });

  group('PC-CMV', () {
    test('pressure is PEEP + Pinsp and volume is Pinsp * C when time allows', () {
      final settings = VentSettings.initial().withMode(VentMode.pcCmv);
      final vent = Ventilator(settings: settings);
      run(vent, 20);
      final m = vent.measurements!;
      expect(m.peakPressure, closeTo(20, 1e-6));
      // Ti = 1 s = 2 tau -> 1 - e^-2 = 86 % of 15 * 50 = 750 mL.
      expect(m.exhaledVolume, closeTo(750 * (1 - 0.1353), 5));
      expect(m.plateauPressure, lessThanOrEqualTo(m.peakPressure));
    });

    test('lower compliance gives a smaller tidal volume', () {
      final settings = VentSettings.initial().withMode(VentMode.pcCmv);
      final normal = Ventilator(settings: settings);
      final stiff = Ventilator(settings: settings, lung: const Lung(compliance: 20, resistance: 10));
      run(normal, 10);
      run(stiff, 10);
      expect(stiff.measurements!.exhaledVolume, lessThan(normal.measurements!.exhaledVolume / 2));
    });
  });

  group('settings and time', () {
    test('new settings take effect from the next breath', () {
      final vent = Ventilator();
      run(vent, 0.5); // inside the first inspiration
      vent.settings = vent.settings.withValue(VentSetting.tidalVolume, 300);
      run(vent, 60 / 14);
      // The first breath finished with the old volume.
      expect(vent.measurements!.exhaledVolume, closeTo(500, 3));
      run(vent, 10);
      expect(vent.measurements!.exhaledVolume, closeTo(300, 3));
    });

    test('pause stops time and samples', () {
      final vent = Ventilator();
      vent.pause();
      final s = run(vent, 2);
      expect(s, isEmpty);
      expect(vent.elapsed, Duration.zero);
      vent.resume();
      expect(run(vent, 1), isNotEmpty);
    });

    test('sample rate is respected', () {
      final vent = Ventilator(sampleRate: 100);
      final s = <VentSample>[];
      vent.advance(const Duration(seconds: 1), onSample: s.add);
      expect(s.length, 100);
    });

    test('onBreath is called once per breath', () {
      final vent = Ventilator();
      var count = 0;
      vent.advance(const Duration(seconds: 31), onBreath: () => count++);
      expect(count, 7); // 14/min
      expect(vent.breathCount, 7);
    });

    test('reset restores the initial state', () {
      final vent = Ventilator();
      vent.settings = vent.settings.withValue(VentSetting.peep, 10);
      vent.lung = const Lung(compliance: 20, resistance: 20);
      run(vent, 10);
      vent.pause();
      vent.reset();
      expect(vent.settings, VentSettings.initial());
      expect(vent.lung, Lung.initial());
      expect(vent.paused, isFalse);
      expect(vent.measurements, isNull);
      expect(vent.breathCount, 0);
      expect(vent.elapsed, Duration.zero);
    });
  });
}
