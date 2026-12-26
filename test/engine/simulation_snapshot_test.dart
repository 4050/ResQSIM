import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/engine/simulation_session.dart';

void main() {
  const second = Duration(seconds: 1);

  test('restore a 30 second transition at 10s, synchronize to 20s and finish at 30s', () {
    final clock = SimulationClock();
    final s = SimulationSession(patient: Patient(clock: clock));
    s.apply(SetTargets({Vital.heartRate: 120}, Duration.zero), session: 0);
    s.apply(SetTargets({Vital.heartRate: 60}, second * 30), session: 0);
    s.apply(const SetFault(SignalFault.plethOff, true), session: 0);
    s.advance(second * 10);
    final saved = s.snapshot();
    expect(saved.version, 1);
    expect(saved.state.vitals[Vital.heartRate], 100);
    expect(clock.elapsed, second * 10);
    expect(() => saved.frame.transitions.clear(), throwsUnsupportedError);
    expect(() => saved.state.faults.clear(), throwsUnsupportedError);
    final copy = SimulationSession.fromSnapshot(saved);
    s.advance(second * 10);
    expect(copy.synchronizeTo(session: 0, sequence: 3, elapsed: clock.elapsed), isTrue);
    expect(copy.patient.vitals[Vital.heartRate], 80);
    expect(copy.patient.progressOf(Vital.heartRate)!.remaining, second * 10);
    expect(copy.synchronizeTo(session: 0, sequence: 3, elapsed: second), isFalse);
    copy.advance(second * 10);
    expect(copy.patient.vitals[Vital.heartRate], 60);
    expect(copy.faults, contains(SignalFault.plethOff));
    expect(saved.state.vitals[Vital.heartRate], 100);
    expect(s.patient.vitals[Vital.heartRate], 80);
  });

  test('pause, override and reset prevent extrapolation from an obsolete clock', () {
    final s = SimulationSession();
    s.apply(SetTargets({Vital.spo2: 60}, second * 10), session: 0);
    s.advance(second);
    s.apply(const SetPaused(true), session: 0);
    final copy = SimulationSession.fromSnapshot(s.snapshot());
    copy.advance(second * 20);
    expect(copy.patient.elapsed, second);
    expect(copy.synchronizeTo(session: 0, sequence: 2, elapsed: second * 2), isFalse);
    copy.apply(const SetPaused(false), session: 0);
    expect(copy.synchronizeTo(session: 0, sequence: 4, elapsed: second * 2), isFalse);
    copy.apply(const ResetSession(), session: 0);
    expect(copy.synchronizeTo(session: 0, sequence: 1, elapsed: second), isFalse);
    expect(copy.patient.elapsed, Duration.zero);
  });

  test('different frame cadences preserve overlapping pressure transitions, including clipping', () {
    final s = SimulationSession();
    s.apply(SetTargets({Vital.diastolic: 40}, second * 20), session: 0);
    s.apply(SetTargets({Vital.systolic: 60}, second * 2), session: 0);
    s.advance(second * 2);
    expect(s.patient.vitals[Vital.diastolic], 60);
    final saved = s.snapshot();
    for (final fps in [30, 60, 120]) {
      final copy = SimulationSession.fromSnapshot(saved);
      var previous = Duration.zero;
      for (var frame = 1; frame <= 12 * fps; frame++) {
        final now = Duration(microseconds: frame * 1000000 ~/ fps);
        copy.advance(now - previous);
        previous = now;
        if (frame == 5 * fps) expect(copy.patient.vitals[Vital.diastolic], 60);
      }
      expect(copy.patient.elapsed, second * 14);
      expect(copy.patient.vitals[Vital.diastolic], 52);
    }
  });
}
