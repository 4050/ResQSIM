import 'patient.dart';
import 'vent_alarms.dart';
import 'ventilator.dart';

sealed class SimulationCommand {
  const SimulationCommand();
}

final class SetTargets extends SimulationCommand {
  SetTargets(Map<Vital, double> values, this.over) : targets = Map.unmodifiable(values);
  final Map<Vital, double> targets;
  final Duration over;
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
      faults = source.faults;

  final int session;
  final int sequence;
  final Duration elapsed;
  final bool paused;
  final VitalSigns vitals;
  final Set<SignalFault> faults;
}

/// In-memory checkpoint for a fresh replica. Bedside settings stay local.
/// Network serialization and station identity belong to the recovery layer.
final class SimulationSnapshot {
  SimulationSnapshot._(SimulationSession source, this.lung, Set<VentAlarm> alarms)
    : version = currentVersion,
      state = source.state,
      frame = source.patient.captureFrame(),
      manualAlarms = Set.unmodifiable(alarms);

  static const currentVersion = 1;
  final int version;
  final SimulationState state;
  final PatientFrame frame;
  final Lung? lung;
  final Set<VentAlarm> manualAlarms;
}

/// Manual patient controls. Time advances only existing instructor transitions.
/// A session number identifies a reset generation within this controller.
class SimulationSession {
  SimulationSession({Patient? patient}) : patient = patient ?? Patient(), _id = 0, _sequence = 0, _faults = const {};

  SimulationSession.fromSnapshot(SimulationSnapshot snapshot)
    : patient = snapshot.frame.restore(),
      _id = snapshot.state.session,
      _sequence = snapshot.state.sequence,
      _faults = snapshot.state.faults;

  SimulationState get state => SimulationState._(this);
  SimulationSnapshot snapshot({Lung? lung, Set<VentAlarm> manualAlarms = const {}}) =>
      SimulationSnapshot._(this, lung, manualAlarms);

  final Patient patient;
  int _id;
  int get id => _id;
  int _sequence;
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
      case SetFault(:final fault, :final active):
        if (_faults.contains(fault) == active) return null;
        final next = {..._faults};
        active ? next.add(fault) : next.remove(fault);
        _faults = Set.unmodifiable(next);
      case AddNote(:final text, :final at):
        if (text.trim().isEmpty) return null;
        patient.addNote(text, at: at);
      case ResetSession():
        _undo = null;
        patient.reset();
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
