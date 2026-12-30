// Patient state controlled by the instructor. Pure Dart: no Flutter, no
// browser, so it is unit-testable and can later run on a separate host
// tablet.
//
// Stage 1 is fully manual: the instructor sets a target value for a vital
// sign and a transition time, and the value moves there linearly. There are
// no automatic scenario transitions yet.

import 'dart:math' as math;

import 'session_log.dart';

export 'package:resqsim_waveforms/resqsim_waveforms.dart' show CapnoProfile;

enum SignalFault { motion, electrode, perfusion, ecgOff, plethOff, cuffOff, capnoOff, respirationOff }

/// Vital signs shown on the monitor in stage 1.
enum Vital {
  heartRate(min: 0, max: 250, step: 1),
  spo2(min: 50, max: 100, step: 1),
  systolic(min: 0, max: 250, step: 1),
  diastolic(min: 0, max: 150, step: 1),
  respRate(min: 0, max: 60, step: 1),
  etco2(min: 0, max: 100, step: 1);

  const Vital({required this.min, required this.max, required this.step});

  /// Technical limits of the instructor's slider. These are not clinical
  /// normal ranges, only what the simulator lets the instructor set.
  final double min;
  final double max;

  /// Smallest change the instructor's +/- buttons make.
  final double step;

  double clamp(double value) => value.clamp(min, max).toDouble();
}

/// One snapshot of all vital signs.
class VitalSigns {
  const VitalSigns(this._values);

  /// Starting values for a new session.
  ///
  /// TODO(clinician): review these default adult values before release.
  /// They are placeholders for a "stable adult" and are not taken from a
  /// guideline yet.
  factory VitalSigns.initial() => const VitalSigns({
    Vital.heartRate: 75,
    Vital.spo2: 98,
    Vital.systolic: 120,
    Vital.diastolic: 80,
    Vital.respRate: 14,
    Vital.etco2: 38,
  });

  final Map<Vital, double> _values;

  VitalSigns frozenCopy() => VitalSigns(Map.unmodifiable(_values));

  double operator [](Vital v) => _values[v]!;

  VitalSigns copyWith(Vital v, double value) => VitalSigns({..._values, v: value});

  @override
  bool operator ==(Object other) => other is VitalSigns && Vital.values.every((v) => other[v] == this[v]);

  @override
  int get hashCode => Object.hashAll(Vital.values.map((v) => this[v]));

  @override
  String toString() => 'VitalSigns(${Vital.values.map((v) => '${v.name}: ${this[v]}').join(', ')})';
}

/// A linear move of one vital sign from [from] to [to].
final class VitalTransition {
  const VitalTransition(this.from, this.to, this.start, this.duration);

  final double from;
  final double to;
  final Duration start;
  final Duration duration;

  double valueAt(Duration now) {
    if (duration <= Duration.zero) return to;
    final t = (now - start).inMicroseconds / duration.inMicroseconds;
    if (t >= 1) return to;
    if (t <= 0) return from;
    return from + (to - from) * t;
  }

  bool isDoneAt(Duration now) => now - start >= duration;
}

/// Driven by simulation deltas, never by the device wall clock.
final class SimulationClock {
  Duration _elapsed = Duration.zero;
  bool _paused = false;
  bool _bound = false;
  void _bind() {
    if (_bound) throw StateError('A simulation clock belongs to one patient');
    _bound = true;
  }

  bool _advance(Duration dt) {
    if (_paused || dt <= Duration.zero) return false;
    _elapsed += dt;
    return true;
  }

  Duration get elapsed => _elapsed;
  bool get paused => _paused;
}

/// Preserve raw trajectories rather than the displayed pressure pair, which
/// may temporarily be clipped while the two pressures move at different rates.
final class PatientFrame {
  PatientFrame._(Patient patient)
    : elapsed = patient.elapsed,
      paused = patient.paused,
      base = patient._base.frozenCopy(),
      transitions = Map.unmodifiable(patient._transitions);

  final Duration elapsed;
  final bool paused;
  final VitalSigns base;
  final Map<Vital, VitalTransition> transitions;

  Patient restore() {
    final patient = Patient(initial: base);
    patient._clock._elapsed = elapsed;
    patient._clock._paused = paused;
    patient._transitions.addAll(transitions);
    return patient;
  }
}

/// The simulated patient: current vital signs, transitions, pause and the
/// session log.
///
/// Time only moves through [advance], so the model is deterministic and the
/// UI decides how often to call it (once per frame).
class Patient {
  Patient({VitalSigns? initial, SimulationClock? clock})
    : _base = initial ?? VitalSigns.initial(),
      _clock = clock ?? SimulationClock() {
    _clock._bind();
  }

  final SimulationClock _clock;
  VitalSigns _base;
  final Map<Vital, VitalTransition> _transitions = {};
  PatientFrame captureFrame() => PatientFrame._(this);

  /// Everything that happened in this session, in time order.
  final SessionLog log = SessionLog();

  /// Session time. It does not move while paused.
  Duration get elapsed => _clock.elapsed;

  bool get paused => _clock.paused;

  VitalSigns? _snapshot;

  /// Share a snapshot across the display, audio and network until time or targets change.
  VitalSigns get vitals {
    if (_transitions.isEmpty) return _base;
    return _snapshot ??= _currentVitals();
  }

  VitalSigns _currentVitals() {
    final values = {
      ..._base._values,
      for (final entry in _transitions.entries) entry.key: entry.value.valueAt(elapsed),
    };
    // Targets are kept in order by [setTarget], but the pair can cross on the
    // way when the two pressures move at different speeds.
    values[Vital.diastolic] = math.min(values[Vital.diastolic]!, values[Vital.systolic]!);
    return VitalSigns(values);
  }

  /// Value the vital sign is moving to (or its current value if it is not
  /// moving).
  double targetOf(Vital vital) => _transitions[vital]?.to ?? _base[vital];

  /// Whether [vital] is still moving towards its target.
  bool isMoving(Vital vital) => _transitions.containsKey(vital);

  /// Uses the simulation clock so pause and trajectory restoration stay in sync.
  ({double fraction, Duration remaining})? progressOf(Vital vital) {
    final tr = _transitions[vital];
    if (tr == null) return null;
    final elapsed = this.elapsed - tr.start;
    return (fraction: elapsed.inMicroseconds / tr.duration.inMicroseconds, remaining: tr.duration - elapsed);
  }

  /// Moves [vital] to [value] over [over]. A zero duration changes it at once.
  ///
  /// The value is clamped to the slider limits, and diastolic pressure is
  /// kept at or below systolic (comparing targets). A new target replaces a
  /// running transition and starts from the current value, so there are no
  /// jumps.
  void setTarget(Vital vital, double value, {Duration over = Duration.zero}) {
    var target = vital.clamp(value);
    if (vital == Vital.diastolic && target > targetOf(Vital.systolic)) {
      target = targetOf(Vital.systolic);
    }
    if (vital == Vital.systolic && target < targetOf(Vital.diastolic)) {
      target = targetOf(Vital.diastolic);
    }
    final from = _transitions[vital]?.valueAt(elapsed) ?? _base[vital];
    _snapshot = null;
    _base = _base.copyWith(vital, from);
    if (over <= Duration.zero) {
      _transitions.remove(vital);
      _base = _base.copyWith(vital, target);
    } else {
      _transitions[vital] = VitalTransition(from, target, elapsed, over);
    }
    log.add(LogEntry.vitalChange(elapsed, vital, target, over));
  }

  /// Restore the previous trajectory at the current simulation time.
  /// Neither the clock nor the session log should jump back on undo.
  void Function() captureTrajectory() {
    final base = _base;
    final transitions = Map.of(_transitions);
    return () {
      _snapshot = null;
      _base = base;
      _transitions.clear();
      for (final entry in transitions.entries) {
        if (entry.value.isDoneAt(elapsed)) {
          _base = _base.copyWith(entry.key, entry.value.to);
        } else {
          _transitions[entry.key] = entry.value;
        }
      }
    };
  }

  /// Moves the clock forward by [dt]. Does nothing while paused.
  void advance(Duration dt) {
    if (!_clock._advance(dt)) return;
    if (_transitions.isEmpty) return;
    _snapshot = null;
    final done = [
      for (final e in _transitions.entries)
        if (e.value.isDoneAt(elapsed)) e.key,
    ];
    for (final vital in done) {
      _base = _base.copyWith(vital, _transitions.remove(vital)!.to);
    }
  }

  void pause() {
    if (_clock._paused) return;
    _clock._paused = true;
    log.add(LogEntry.paused(elapsed));
  }

  void resume() {
    if (!_clock._paused) return;
    _clock._paused = false;
    log.add(LogEntry.resumed(elapsed));
  }

  /// Adds an instructor note stamped with [at], the session time when the
  /// instructor pressed "Note" (not when they finished typing).
  void addNote(String text, {Duration? at}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    log.add(LogEntry.note(at ?? elapsed, trimmed));
  }

  /// Starts a new session: initial vitals, clock at zero, empty log.
  void reset({VitalSigns? initial}) {
    _snapshot = null;
    _base = initial ?? VitalSigns.initial();
    _transitions.clear();
    _clock._elapsed = Duration.zero;
    _clock._paused = false;
    log.clear();
  }
}
