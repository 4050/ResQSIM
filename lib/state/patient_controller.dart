import 'package:flutter/foundation.dart';

import '../engine/patient.dart';
import 'patient_source.dart';

/// Wraps the engine's [Patient] for the UI: notifies listeners after every
/// instructor action at once, and while time runs at most every
/// [refreshInterval], so numbers update a few times a second instead of
/// rebuilding widgets on every frame.
class PatientController extends ChangeNotifier implements PatientSource {
  PatientController({Patient? patient, this.refreshInterval = const Duration(milliseconds: 250)})
    : patient = patient ?? Patient();

  final Patient patient;
  final Duration refreshInterval;
  Duration _sinceNotify = Duration.zero;

  @override
  VitalSigns get vitals => patient.vitals;
  @override
  bool get paused => patient.paused;
  @override
  Duration get elapsed => patient.elapsed;

  /// Called once per frame by the monitor.
  @override
  void advance(Duration dt) {
    if (patient.paused) return;
    patient.advance(dt);
    _sinceNotify += dt;
    if (_sinceNotify >= refreshInterval) {
      _sinceNotify = Duration.zero;
      notifyListeners();
    }
  }

  int _action = 0;

  /// The clock shows seconds. Preserve the full cadence during transitions.
  ({int action, int second, Duration? progress}) get panelState => (
    action: _action,
    second: elapsed.inSeconds,
    progress: Vital.values.any(patient.isMoving) ? elapsed : null,
  );

  void _publishAction() {
    _action++;
    notifyListeners();
  }

  VoidCallback? _undo;
  bool get canUndo => _undo != null;

  void undoTargets(String logMessage) {
    final restore = _undo;
    if (restore == null) return;
    _undo = null;
    restore();
    patient.addNote(logMessage);
    _publishAction();
  }

  /// Applies every target in [targets] that differs from the current one.
  void applyTargets(Map<Vital, double> targets, Duration over) {
    if (!targets.entries.any((e) => patient.targetOf(e.key) != e.value)) return;
    _undo = patient.captureTrajectory();
    // Systolic first when it rises, diastolic first when it falls, so the
    // "diastolic not above systolic" rule never cuts the instructor's values.
    final order = [...Vital.values];
    final sys = targets[Vital.systolic];
    if (sys != null && sys < patient.targetOf(Vital.systolic)) {
      order
        ..remove(Vital.diastolic)
        ..insert(order.indexOf(Vital.systolic), Vital.diastolic);
    }
    for (final vital in order) {
      final value = targets[vital];
      if (value == null || value == patient.targetOf(vital)) continue;
      patient.setTarget(vital, value, over: over);
    }
    _publishAction();
  }

  void togglePause() {
    patient.paused ? patient.resume() : patient.pause();
    _publishAction();
  }

  void addNote(String text, Duration at) {
    patient.addNote(text, at: at);
    _publishAction();
  }

  /// Counts [reset]s, so linked devices (the ventilator) can start over too.
  Set<SignalFault> _faults = const {};
  @override
  Set<SignalFault> get faults => _faults;
  void toggleFault(SignalFault fault) {
    final next = {..._faults};
    if (!next.remove(fault)) next.add(fault);
    _faults = Set.unmodifiable(next);
    _publishAction();
  }

  @override
  int get session => _session;
  int _session = 0;

  void reset() {
    _undo = null;
    patient.reset();
    _session++;
    _faults = const {};
    _publishAction();
  }
}
