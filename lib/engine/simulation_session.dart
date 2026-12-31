import 'dart:math';

import 'package:resqsim_ventilation/resqsim_ventilation.dart';

import 'patient.dart';

sealed class SimulationCommand {
  const SimulationCommand();
}

final class SetTargets extends SimulationCommand {
  SetTargets(Map<Vital, double> values, this.over) : targets = Map.unmodifiable(values);
  final Map<Vital, double> targets;
  final Duration over;
}

final class SetCapnoProfile extends SimulationCommand {
  const SetCapnoProfile(this.profile);
  final CapnoProfile profile;
}

final class SetFault extends SimulationCommand {
  const SetFault(this.fault, this.active);
  final SignalFault fault;
  final bool active;
}

final class SetPaused extends SimulationCommand {
  const SetPaused(this.paused);
  final bool paused;
}

final class AddNote extends SimulationCommand {
  const AddNote(this.text, this.at);
  final String text;
  final Duration at;
}

final class UndoTargets extends SimulationCommand {
  const UndoTargets(this.message);
  final String message;
}

/// Instructor-owned inputs only. The trainee owns the bedside settings.
final class SetVentilatorControls extends SimulationCommand {
  SetVentilatorControls(this.lung, Set<VentAlarm> alarms)
    : manual = Set.unmodifiable(alarms.where(VentAlarms.manualChoices.contains));

  final Lung lung;
  final Set<VentAlarm> manual;
}

final class ResetSession extends SimulationCommand {
  const ResetSession();
}

typedef SimulationEvent = ({int session, int sequence, Duration elapsed, SimulationCommand command});

/// One atomic read for the monitor. No log or identifying notes are shared.
final class SimulationState {
  SimulationState._(SimulationSession source)
    : session = source.id,
      sequence = source._sequence,
      elapsed = source.patient.elapsed,
      paused = source.patient.paused,
      vitals = source.patient.vitals.frozenCopy(),
      capnoProfile = source.capnoProfile,
      faults = source.faults;

  final int session;
  final int sequence;
  final Duration elapsed;
  final bool paused;
  final VitalSigns vitals;
  final CapnoProfile capnoProfile;
  final Set<SignalFault> faults;
}

/// In-memory checkpoint for a fresh replica. Bedside settings stay local.
/// The station survives a restore, independently of patient resets.
final class SimulationSnapshot {
  SimulationSnapshot._(SimulationSession source)
    : stationId = source.stationId,
      version = currentVersion,
      state = source.state,
      frame = source.patient.captureFrame(),
      lung = source.lung,
      manualAlarms = source.manualAlarms;

  static const currentVersion = 1;
  final String stationId;
  final int version;
  final SimulationState state;
  final PatientFrame frame;
  final Lung lung;
  final Set<VentAlarm> manualAlarms;
}

/// Manual patient controls. Time advances only existing instructor transitions.
/// A session number identifies a reset generation within this controller.
class SimulationSession {
  // A routing label for accidental cross-pairing, not an authentication secret.
  static String _newStationId() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  final String stationId;

  SimulationSession({Patient? patient})
    : stationId = _newStationId(),
      patient = patient ?? Patient(),
      _id = 0,
      _sequence = 0,
      _faults = const {};

  SimulationSession.fromSnapshot(SimulationSnapshot snapshot)
    : stationId = snapshot.stationId,
      patient = snapshot.frame.restore(),
      _id = snapshot.state.session,
      _sequence = snapshot.state.sequence,
      _faults = snapshot.state.faults {
    _capnoProfile = snapshot.state.capnoProfile;
    _lung = snapshot.lung;
    _manual = snapshot.manualAlarms;
  }

  SimulationState get state => SimulationState._(this);
  SimulationSnapshot snapshot() => SimulationSnapshot._(this);

  Lung _lung = Lung.initial();
  Lung get lung => _lung;
  Set<VentAlarm> _manual = const {};
  Set<VentAlarm> get manualAlarms => _manual;

  final Patient patient;
  int _id;
  int get id => _id;
  int _sequence;
  int get revision => _sequence;
  CapnoProfile _capnoProfile = CapnoProfile.normal;
  CapnoProfile get capnoProfile => _capnoProfile;
  Set<SignalFault> _faults;
  Set<SignalFault> get faults => _faults;
  void Function()? _undo;
  bool get canUndo => _undo != null;

  void advance(Duration dt) => patient.advance(dt);

  /// Catch up only if no manual action is missing. A different sequence
  /// requires a fresh snapshot, never extrapolation across an override.
  bool synchronizeTo({required int session, required int sequence, required Duration elapsed}) {
    if (session != id || sequence != _sequence || elapsed < patient.elapsed) return false;
    if (elapsed == patient.elapsed) return true;
    if (patient.paused) return false;
    advance(elapsed - patient.elapsed);
    return true;
  }

  /// Return one event per accepted action. Never replay a previous session's commands.
  SimulationEvent? apply(SimulationCommand command, {required int session}) {
    if (session != _id) return null;
    switch (command) {
      case SetTargets(:final targets, :final over):
        if (!targets.entries.any((e) => patient.targetOf(e.key) != e.value)) return null;
        _undo = patient.captureTrajectory();
        _applyTargets(targets, over);
      case UndoTargets(:final message):
        final restore = _undo;
        if (restore == null) return null;
        _undo = null;
        restore();
        patient.addNote(message);
      case SetPaused(:final paused):
        if (patient.paused == paused) return null;
        paused ? patient.pause() : patient.resume();
      case SetCapnoProfile(:final profile):
        if (_capnoProfile == profile) return null;
        _capnoProfile = profile;
      case SetFault(:final fault, :final active):
        if (_faults.contains(fault) == active) return null;
        final next = {..._faults};
        active ? next.add(fault) : next.remove(fault);
        _faults = Set.unmodifiable(next);
      case AddNote(:final text, :final at):
        if (text.trim().isEmpty) return null;
        patient.addNote(text, at: at);
      case SetVentilatorControls(:final lung, :final manual):
        if (_lung == lung && _manual.length == manual.length && _manual.containsAll(manual)) return null;
        _lung = lung;
        _manual = manual;
      case ResetSession():
        _lung = Lung.initial();
        _manual = const {};
        _undo = null;
        patient.reset();
        _capnoProfile = CapnoProfile.normal;
        _faults = const {};
        _id++;
        _sequence = 0;
    }
    return (session: _id, sequence: ++_sequence, elapsed: patient.elapsed, command: command);
  }

  void _applyTargets(Map<Vital, double> targets, Duration over) {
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
  }
}
