// Capnogram (CO2 waveform) generator. Pure Dart.
//
// One breath cycle follows the textbook phases of a time capnogram:
// inspiratory baseline (phase I), rapid expiratory upstroke (phase II),
// slowly rising alveolar plateau ending at EtCO2 (phase III), and a rapid
// downstroke when inspiration starts (phase 0).
//
// TODO(clinician): review the phase proportions below (expiration share of
// the cycle, upstroke and downstroke widths, plateau slope). They give the
// typical shape but are not taken from a specific guideline yet.

import 'dart:math' as math;

/// Share of the breath cycle spent in expiration (CO2 above baseline).
const double _expirationShare = 0.6;

/// Upstroke and downstroke widths as a share of the cycle.
const double _upstrokeShare = 0.06;
const double _downstrokeShare = 0.04;

/// Plateau starts at this share of EtCO2 and rises to 1.0 (phase III slope).
const double _plateauStart = 0.9;

/// Illustrative training shapes. No profile changes a patient target.
enum CapnoProfile { normal, sharkFin, rebreathing, cleft }

/// CO2 as a share of EtCO2 (0..1) at [phase] of the breath cycle (0..1).
/// The cycle starts with expiration.
double capnoShape(double phase, [CapnoProfile profile = CapnoProfile.normal]) {
  final p = phase - phase.floorToDouble();
  if (profile == CapnoProfile.sharkFin && p < _expirationShare) {
    final t = p / _expirationShare;
    return t * (2 - t);
  }
  final value = _normalShape(p);
  return switch (profile) {
    CapnoProfile.rebreathing => 0.16 + 0.84 * value,
    CapnoProfile.cleft => value * (1 - 0.42 * _smooth(1 - (p - 0.36).abs() / 0.07)),
    _ => value,
  };
}

double _normalShape(double p) {
  if (p >= _expirationShare + _downstrokeShare) return 0; // phase I
  if (p >= _expirationShare) {
    // Phase 0: downstroke as inspiration begins.
    final s = (p - _expirationShare) / _downstrokeShare;
    return (1 - _smooth(s)) * _plateauEnd(1);
  }
  if (p < _upstrokeShare) {
    // Phase II: upstroke.
    return _smooth(p / _upstrokeShare) * _plateauStart;
  }
  // Phase III: plateau slowly rising to EtCO2.
  final s = (p - _upstrokeShare) / (_expirationShare - _upstrokeShare);
  return _plateauEnd(s);
}

double _plateauEnd(double s) => _plateauStart + (1 - _plateauStart) * s;

/// Smooth 0..1 step (cosine ease), so corners are not razor-sharp.
double _smooth(double s) => 0.5 - 0.5 * math.cos(math.pi * s.clamp(0.0, 1.0));

/// Streaming capnogram generator at a fixed sample rate.
///
/// A faster respiratory rate speeds up the current breath, so a rate climbing
/// from zero is not held back by the long breath it started with. A slower one
/// takes effect from the next breath. A new EtCO2 changes the amplitude at
/// once. A rate of 0 interrupts the current breath immediately.
class CapnoGenerator {
  CapnoGenerator({this.sampleRate = 250, double respRate = 14, this.etco2 = 38}) {
    this.respRate = respRate;
  }

  final int sampleRate;
  CapnoProfile profile = CapnoProfile.normal;

  /// End-tidal CO2 in mmHg: the height of the plateau.
  double etco2;

  double _respRate = 14;
  double _breathRate = 14; // rate at the start of the current breath
  double? _phase; // 0..1 of the current breath; null during apnoea

  double get respRate => _respRate;
  set respRate(double perMin) {
    _respRate = perMin.clamp(0, 60).toDouble();
    if (_respRate == 0) {
      _phase = null;
    } else if (_phase == null) {
      _phase = 0;
      _breathRate = _respRate;
    }
  }

  /// Generates [count] samples in mmHg and calls [emit] for each.
  void generate(int count, void Function(double co2) emit) {
    final dt = 1 / sampleRate;
    for (var i = 0; i < count; i++) {
      final phase = _phase;
      if (phase == null) {
        emit(0);
        continue;
      }
      emit(capnoShape(phase, profile) * etco2);
      final next = phase + math.max(_breathRate, _respRate) / 60 * dt;
      if (next < 1) {
        _phase = next;
      } else {
        _phase = _respRate > 0 ? next - 1 : null;
        _breathRate = _respRate;
      }
    }
  }
}
