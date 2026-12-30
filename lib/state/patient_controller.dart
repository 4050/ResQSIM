import 'package:flutter/foundation.dart';

import '../engine/patient.dart';
import '../engine/simulation_session.dart';
import '../engine/vent_alarms.dart';
import '../engine/ventilator.dart';
import 'patient_source.dart';

/// Wraps the engine's [Patient] for the UI: notifies listeners after every
/// instructor action at once, and while time runs at most every
/// [refreshInterval], so numbers update a few times a second instead of
/// rebuilding widgets on every frame.
class PatientController extends ChangeNotifier implements PatientSource {
  PatientController({Patient? patient, this.refreshInterval = const Duration(milliseconds: 250)})
    : _core = SimulationSession(patient: patient);

  PatientController.fromSnapshot(
    SimulationSnapshot snapshot, {
    this.refreshInterval = const Duration(milliseconds: 250),
  }) : _core = SimulationSession.fromSnapshot(snapshot);

  final SimulationSession _core;
  int get revision => _core.revision;
  String get stationId => _core.stationId;
  SimulationState get state => _core.state;
  SimulationSnapshot snapshot() => _core.snapshot();
  Lung get lung => _core.lung;
  Set<VentAlarm> get manualAlarms => _core.manualAlarms;

  void setVentilatorControls(Lung lung, Set<VentAlarm> manual) => _dispatch(SetVentilatorControls(lung, manual));

  Patient get patient => _core.patient;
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
    if (patient.paused || dt <= Duration.zero) return;
    _core.advance(dt);
    _sinceNotify += dt;
    if (_sinceNotify >= refreshInterval) {
      _sinceNotify = Duration.zero;
      notifyListeners();
    }
  }

  int _action = 0;

  /// The clock shows seconds. Preserve the full cadence during transitions.
  ({int action, int second, Duration? progress}) get panelState =>
      (action: _action, second: elapsed.inSeconds, progress: Vital.values.any(patient.isMoving) ? elapsed : null);

  void _dispatch(SimulationCommand command, {int? generation}) {
    final event = _core.apply(command, session: generation ?? session);
    if (event == null) return;
    if (command is ResetSession) _sinceNotify = Duration.zero;
    _action++;
    notifyListeners();
  }

  bool get canUndo => _core.canUndo;
  void undoTargets(String logMessage) => _dispatch(UndoTargets(logMessage));
  void applyTargets(Map<Vital, double> targets, Duration over) => _dispatch(SetTargets(targets, over));
  void togglePause() => _dispatch(SetPaused(!paused));
  void addNote(String text, Duration at, {int? generation}) => _dispatch(AddNote(text, at), generation: generation);

  @override
  CapnoProfile get capnoProfile => _core.capnoProfile;
  void setCapnoProfile(CapnoProfile profile) => _dispatch(SetCapnoProfile(profile));

  @override
  Set<SignalFault> get faults => _core.faults;
  void toggleFault(SignalFault fault) => _dispatch(SetFault(fault, !faults.contains(fault)));

  @override
  int get session => _core.id;
  void reset() => _dispatch(const ResetSession());
}
