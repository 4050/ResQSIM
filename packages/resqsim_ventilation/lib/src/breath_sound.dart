import 'dart:math' as math;

import 'ventilator.dart';

/// Playback parameters for two independent, seamless mono samples.
/// The lung model owns timing. The audio renderer never schedules a breath.
typedef BreathMix = ({double motor, double valve, double speed, double valveSpeed});

extension BreathSound on Ventilator {
  BreathMix get breathSound {
    if (paused || holding || !currentFlow.isFinite) return silentBreath;
    final leak = (lung.leak / 100).clamp(0.0, 1.0);
    final strength = math.sqrt((currentFlow.abs() / 70).clamp(0.0, 1.0));
    final intake = currentFlow > 0 ? strength : 0.0;
    final release = currentFlow < 0 ? strength : 0.0;
    // Separate blower spool and valve hiss. Keep headroom for alarms.
    return (
      motor: .025 + .21 * intake + .03 * release,
      valve: .09 * intake + .26 * release + .15 * leak,
      speed: .71 + .34 * intake + .05 * release,
      valveSpeed: .66 + .24 * release + .38 * intake + .28 * leak,
    );
  }
}

const BreathMix silentBreath = (motor: 0, valve: 0, speed: 1, valveSpeed: 1);
