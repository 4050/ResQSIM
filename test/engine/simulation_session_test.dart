import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/engine/simulation_session.dart';
import 'package:resqsim/state/patient_controller.dart';

void main() {
  const second = Duration(seconds: 1);
  test('time alone never changes manual targets or sensor states', () {
    final s = SimulationSession();
    final initial = s.patient.vitals;
    s.advance(const Duration(hours: 2));
    expect(s.patient.vitals, initial);
    expect(s.faults, isEmpty);
    expect(s.patient.log.length, 0);
  });

  test('manual overrides take effect while paused and undo restores the previous trajectory', () {
    final s = SimulationSession();
    final values = {Vital.heartRate: 125.0};
    final change = SetTargets(values, second * 10);
    values.clear();
    expect(s.apply(change, session: 0)?.sequence, 1);
    s.advance(second * 2);
    expect(s.patient.vitals[Vital.heartRate], 85);
    expect(s.apply(const SetPaused(true), session: 0)?.elapsed, second * 2);
    expect(s.apply(const SetPaused(true), session: 0), isNull);
    s.advance(second * 30);
    expect(s.apply(SetTargets({Vital.heartRate: 0}, Duration.zero), session: 0)?.sequence, 3);
    expect(s.patient.vitals[Vital.heartRate], 0);
    s.apply(const UndoTargets('Undo'), session: 0);
    expect(s.patient.vitals[Vital.heartRate], 85);
    s.apply(const SetPaused(false), session: 0);
    s.advance(second * 8);
    expect(s.patient.vitals[Vital.heartRate], 125);
  });

  test('reset clears faults and undo, rejects late commands and restarts sequence', () {
    final s = SimulationSession();
    const fault = SetFault(SignalFault.ecgOff, true);
    s.apply(fault, session: 0);
    expect(s.faults, contains(fault.fault));
    expect(s.apply(fault, session: 0), isNull);
    s.apply(SetTargets({Vital.respRate: 0}, second), session: 0);
    s.advance(second);
    final reset = s.apply(const ResetSession(), session: 0)!;
    expect(reset.session, 1);
    expect(reset.sequence, 1);
    expect(reset.elapsed, Duration.zero);
    expect(s.canUndo, isFalse);
    expect(s.apply(fault, session: 0), isNull);
    expect(s.apply(const ResetSession(), session: 0), isNull);
    expect(s.faults, isEmpty);
    expect(s.patient.vitals, VitalSigns.initial());
    expect(s.apply(fault, session: 1)?.sequence, 2);
  });

  test('a note started before reset cannot enter a new patient log', () {
    final c = PatientController();
    addTearDown(c.dispose);
    final old = c.session;
    c.reset();
    c.addNote('Old patient', second, generation: old);
    expect(c.patient.log.length, 0);
    c.addNote('New patient', Duration.zero, generation: c.session);
    expect(c.patient.log.length, 1);
  });
}
