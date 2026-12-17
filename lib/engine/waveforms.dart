// Monitor waveform generators. Pure Dart: no Flutter, no browser,
// so they are unit-testable and portable.

import 'dart:math' as math;

enum LimbLead {
  i,
  ii,
  iii;

  String get label => name.toUpperCase();
}

/// One Gaussian wave: amplitude, center and width in seconds.
class _Wave {
  const _Wave(this.amp, this.center, this.width);
  final double amp;
  final double center;
  final double width;

  double at(double t) {
    final d = (t - center) / width;
    return amp * math.exp(-0.5 * d * d);
  }
}

/// Shape of one sinus P-QRS-T complex.
///
/// [t] is time since the start of the cycle, [rr] the cycle length (s).
/// QRS width is rate-independent; QT scales with RR (Bazett), so in
/// tachycardia T moves closer to QRS, as on a real ECG.
/// Value in millivolts, R ≈ 1 mV.
double sinusBeat(double t, double rr, {LimbLead lead = LimbLead.ii}) {
  final qtScale = math.sqrt(rr.clamp(0.25, 2.0));
  final waves = <_Wave>[
    const _Wave(0.15, 0.10, 0.025), // P
    const _Wave(-0.12, 0.190, 0.010), // Q
    const _Wave(1.05, 0.210, 0.011), // R
    const _Wave(-0.25, 0.232, 0.011), // S
    _Wave(0.30, 0.21 + 0.25 * qtScale, 0.045 * qtScale), // T
  ];
  // Simplified training projections. III is the difference II - I.
  const projection = [.75, .6, .68, .4, .85];
  var second = 0.0;
  var first = 0.0;
  for (var i = 0; i < waves.length; i++) {
    final value = waves[i].at(t);
    second += value;
    if (lead != LimbLead.ii) first += projection[i] * value;
  }
  return switch (lead) {
    LimbLead.i => first,
    LimbLead.ii => second,
    LimbLead.iii => second - first,
  };
}

/// Time from cycle start to the R peak (s). Used to sync the pleth
/// wave and the beep with QRS.
const double rPeakTime = 0.21;

/// SpO2 pleth wave [t] seconds after the R peak. Value roughly 0..1.
double plethPulse(double t) {
  const delay = 0.20; // pulse reaches the finger later than R on the ECG
  final s = t - delay;
  if (s < -0.2) return 0; // Gaussian tail is negligible here, so no visible step
  final systolic = math.exp(-0.5 * math.pow((s - 0.12) / 0.07, 2));
  final dicrotic = 0.35 * math.exp(-0.5 * math.pow((s - 0.36) / 0.08, 2));
  return systolic + dicrotic;
}

/// Streaming ECG and pleth generator at a fixed sample rate.
///
/// A new heart rate takes effect from the next beat, without visual jumps.
/// A rate below [minHeartRate] means no electrical activity: a flat line and
/// no pulse wave.
class VitalsGenerator {
  VitalsGenerator({this.sampleRate = 250, double heartRate = 75}) {
    this.heartRate = heartRate;
    _rr = _beating ? 60 / _heartRate : 0.5;
  }

  final int sampleRate;
  LimbLead lead = LimbLead.ii;
  double _heartRate = 75;
  late double _rr;
  double _tInBeat = 0;
  double? _sinceLastR;
  double? _sinceBeforeLastR;

  /// Called on every R peak (for the beep and pulse indicator).
  void Function()? onBeat;

  double get heartRate => _heartRate;
  set heartRate(double bpm) => _heartRate = bpm.clamp(0, 250).toDouble();

  /// Slowest rate that still produces beats.
  static const double minHeartRate = 1;

  bool get _beating => _heartRate >= minHeartRate;

  /// Generates [count] samples and calls [emit](ecg, pleth) for each.
  void generate(int count, void Function(double ecg, double pleth) emit) {
    final dt = 1 / sampleRate;
    for (var i = 0; i < count; i++) {
      final before = _tInBeat;
      _tInBeat += dt;
      if (_beating && before < rPeakTime && _tInBeat >= rPeakTime) {
        _sinceBeforeLastR = _sinceLastR;
        _sinceLastR = 0;
        onBeat?.call();
      }
      if (_tInBeat >= _rr) {
        _tInBeat -= _rr;
        // While flat, check twice a second whether the heart restarted.
        _rr = _beating ? 60 / _heartRate : 0.5;
      }
      if (_sinceLastR != null) _sinceLastR = _sinceLastR! + dt;
      if (_sinceBeforeLastR != null) _sinceBeforeLastR = _sinceBeforeLastR! + dt;

      final ecg = _beating ? sinusBeat(_tInBeat, _rr, lead: lead) : 0.0;
      var pleth = 0.0;
      if (_sinceLastR != null) pleth += plethPulse(_sinceLastR!);
      if (_sinceBeforeLastR != null) pleth += plethPulse(_sinceBeforeLastR!);
      emit(ecg, pleth);
    }
  }
}
