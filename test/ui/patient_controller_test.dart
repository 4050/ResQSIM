import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/engine/session_log.dart';
import 'package:resqsim/state/patient_controller.dart';

void main() {
  test('advance notifies at most once per refresh interval', () {
    final c = PatientController(refreshInterval: const Duration(milliseconds: 250));
    var calls = 0;
    c.addListener(() => calls++);
    for (var i = 0; i < 60; i++) {
      c.advance(const Duration(microseconds: 16667));
    }
    expect(calls, 4); // 1 s of frames: at 250, 500, 750 and 1000 ms
    expect(c.elapsed.inMilliseconds, closeTo(1000, 1));
  });

  test('advance does nothing while paused', () {
    final c = PatientController();
    c.togglePause();
    c.advance(const Duration(seconds: 5));
    expect(c.elapsed, Duration.zero);
    c.togglePause();
    expect(c.paused, isFalse);
  });

  test('applyTargets only changes values that differ and logs them', () {
    final c = PatientController();
    final initial = VitalSigns.initial();
    c.applyTargets({
      Vital.heartRate: 120,
      Vital.spo2: initial[Vital.spo2],
    }, const Duration(seconds: 30));
    expect(c.patient.targetOf(Vital.heartRate), 120);
    expect(c.patient.log.entries.single.kind, LogKind.vitalChange);
  });

  test('falling blood pressure is applied without clipping', () {
    final c = PatientController(); // 120/80
    c.applyTargets({Vital.systolic: 70, Vital.diastolic: 40}, Duration.zero);
    expect(c.vitals[Vital.systolic], 70);
    expect(c.vitals[Vital.diastolic], 40);
  });

  test('rising blood pressure is applied without clipping', () {
    final c = PatientController();
    c.applyTargets({Vital.systolic: 200, Vital.diastolic: 130}, Duration.zero);
    expect(c.vitals[Vital.systolic], 200);
    expect(c.vitals[Vital.diastolic], 130);
  });

  test('notes and reset notify listeners', () {
    final c = PatientController();
    var calls = 0;
    c.addListener(() => calls++);
    c.addNote('Airway checked', Duration.zero);
    c.reset();
    expect(calls, 2);
    expect(c.patient.log.length, 0);
  });
}
