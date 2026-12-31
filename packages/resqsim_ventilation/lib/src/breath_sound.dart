import 'dart:math' as math;

import 'ventilator.dart';

/// Playback parameters for two independent, seamless mono samples.
/// The lung model owns timing. The audio renderer never schedules a breath.
typedef BreathMix = ({double motor, double valve, double speed, double valveSpeed});

extension BreathSound on Ventilator {
  BreathMix get breathSound {
    if (paused || holding || !currentFlow.isFinite || !currentPressure.isFinite) return silentBreath;
    final leak = (lung.leak / 100).clamp(0.0, 1.0);
    final strength = math.sqrt((currentFlow.abs() / 70).clamp(0.0, 1.0));
    final intake = currentFlow > 0 ? strength : 0.0;
    final release = currentFlow < 0 ? strength : 0.0;
    // A low continuous turbine bed, with pitch rising under load even
    // during constant-flow inspiration. Exhaust falls off faster than RPM.
    final load = (currentPressure / 35).clamp(0.0, 1.0);
    final exhaust = release * release;
    return (
      motor: .019 + .057 * intake + .038 * load,
      valve: .077 * intake + .162 * exhaust + .11 * leak,
      speed: .98 + .07 * intake + .16 * load,
      valveSpeed: 1.02 + .04 * exhaust + .16 * intake + .24 * leak,
    );
  }
}

const BreathMix silentBreath = (motor: 0, valve: 0, speed: 1, valveSpeed: 1);
