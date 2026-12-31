import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';
import 'package:resqsim_waveforms/resqsim_waveforms.dart';

void main() {
  test('A two-second inspiratory hold is phase locked and respects pause', () {
    final vent = Ventilator();
    vent.requestHold(BreathHold.inspiration);
    vent.advance(const Duration(milliseconds: 900));
    expect(vent.holding, isFalse);
    vent.advance(const Duration(milliseconds: 300));
    expect(vent.holding, isTrue);
    expect(vent.holdPressure, closeTo(15, .1));
    vent.pause();
    vent.advance(const Duration(seconds: 3));
    expect(vent.holding, isTrue);
    vent.resume();
    vent.advance(
      const Duration(seconds: 1),
      onSample: (s) {
        expect(s.flow, 0);
        expect(s.volume, closeTo(500, .1));
      },
    );
    vent.advance(const Duration(seconds: 1));
    expect(vent.requested, isNull);
    vent.advance(const Duration(seconds: 4));
    expect(vent.breathCount, 1);
    expect(vent.measurements!.rate, lessThan(14));
  });

  test('Expiratory hold releases at end of cycle and can be cancelled', () {
    final vent = Ventilator();
    vent.requestHold(BreathHold.expiration);
    vent.advance(const Duration(seconds: 5));
    expect(vent.breathCount, 0);
    expect(vent.holding, isTrue);
    expect(vent.holdPressure, closeTo(5, .1));
    vent.cancelHold();
    vent.advance(const Duration(milliseconds: 50));
    expect(vent.breathCount, 1);
    vent.requestHold(BreathHold.expiration);
    vent.advance(const Duration(seconds: 7));
    expect(vent.breathCount, 2);
    expect(vent.requested, isNull);
  });

  for (final mode in VentMode.values) {
    test('Partial leak reduces delivery in ${mode.name}', () {
      final settings = VentSettings.initial().withMode(mode);
      final control = Ventilator(settings: settings)..advance(const Duration(seconds: 6));
      final leaking = Ventilator(settings: settings, lung: Lung.initial().withValue(LungParam.leak, 50))
        ..advance(const Duration(seconds: 6));
      expect(leaking.measurements!.exhaledVolume, closeTo(control.measurements!.exhaledVolume * .5, .01));
    });
  }
  test('Training projections preserve II = I + III', () {
    for (int i = 0; i < 100; i++) {
      final t = i / 100;
      expect(sinusBeat(t, 1), closeTo(sinusBeat(t, 1, lead: LimbLead.i) + sinusBeat(t, 1, lead: LimbLead.iii), 1e-9));
    }
  });
}
