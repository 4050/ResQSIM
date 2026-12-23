import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/engine/session_log.dart';

const _s = Duration(seconds: 1);

void main() {
  test('transition progress follows pause, replacement and completion', () {
    final p = Patient();
    const v = Vital.heartRate;
    p.setTarget(v, 140, over: _s * 10);
    p.advance(_s * 4);
    p.pause();
    p.advance(_s * 3);
    expect(p.progressOf(v), (fraction: 0.4, remaining: _s * 6));
    p.resume();
    p.setTarget(v, 80, over: _s * 2);
    expect(p.progressOf(v), (fraction: 0.0, remaining: _s * 2));
    p.advance(_s * 2);
    expect(p.progressOf(v), isNull);
  });

  group('Vital', () {
    test('clamps to slider limits', () {
      expect(Vital.heartRate.clamp(300), 250);
      expect(Vital.spo2.clamp(10), 50);
      expect(Vital.etco2.clamp(40), 40);
    });

    test('every limit range is valid', () {
      for (final v in Vital.values) {
        expect(v.min, lessThan(v.max), reason: v.name);
        expect(v.step, greaterThan(0), reason: v.name);
      }
    });
  });

  group('VitalSigns', () {
    test('initial values are inside the slider limits', () {
      final v = VitalSigns.initial();
      for (final vital in Vital.values) {
        expect(v[vital], inInclusiveRange(vital.min, vital.max), reason: vital.name);
      }
      expect(v[Vital.diastolic], lessThan(v[Vital.systolic]));
    });

    test('copyWith changes one value and equality compares all', () {
      final a = VitalSigns.initial();
      final b = a.copyWith(Vital.heartRate, 120);
      expect(b[Vital.heartRate], 120);
      expect(b[Vital.spo2], a[Vital.spo2]);
      expect(b, isNot(a));
      expect(b.copyWith(Vital.heartRate, a[Vital.heartRate]), a);
    });
  });

  group('Patient transitions', () {
    test('zero duration changes the value at once', () {
      final p = Patient();
      p.setTarget(Vital.heartRate, 130);
      expect(p.vitals[Vital.heartRate], 130);
      expect(p.isMoving(Vital.heartRate), isFalse);
    });

    test('value moves linearly and stops at the target', () {
      final p = Patient(); // HR 75
      p.setTarget(Vital.heartRate, 135, over: const Duration(seconds: 60));
      expect(p.isMoving(Vital.heartRate), isTrue);
      expect(p.targetOf(Vital.heartRate), 135);

      p.advance(const Duration(seconds: 30));
      expect(p.vitals[Vital.heartRate], closeTo(105, 1e-9));

      p.advance(const Duration(seconds: 45));
      expect(p.vitals[Vital.heartRate], 135);
      expect(p.isMoving(Vital.heartRate), isFalse);
    });

    test('other vitals are not affected', () {
      final p = Patient();
      p.setTarget(Vital.spo2, 80, over: const Duration(seconds: 10));
      p.advance(const Duration(seconds: 5));
      expect(p.vitals[Vital.heartRate], VitalSigns.initial()[Vital.heartRate]);
      expect(p.vitals[Vital.spo2], closeTo(89, 1e-9));
    });

    test('a new target starts from the current value without a jump', () {
      final p = Patient(); // SpO2 98
      p.setTarget(Vital.spo2, 88, over: const Duration(seconds: 10));
      p.advance(const Duration(seconds: 5)); // 93
      p.setTarget(Vital.spo2, 98, over: const Duration(seconds: 10));
      expect(p.vitals[Vital.spo2], closeTo(93, 1e-9));
      p.advance(const Duration(seconds: 5));
      expect(p.vitals[Vital.spo2], closeTo(95.5, 1e-9));
    });

    test('an immediate change cancels a running transition', () {
      final p = Patient();
      p.setTarget(Vital.respRate, 30, over: const Duration(seconds: 10));
      p.advance(_s);
      p.setTarget(Vital.respRate, 8);
      p.advance(const Duration(seconds: 20));
      expect(p.vitals[Vital.respRate], 8);
    });

    test('targets are clamped to slider limits', () {
      final p = Patient();
      p.setTarget(Vital.heartRate, 400);
      expect(p.vitals[Vital.heartRate], 250);
    });

    test('diastolic is kept at or below systolic', () {
      final p = Patient(); // 120/80
      p.setTarget(Vital.diastolic, 140);
      expect(p.vitals[Vital.diastolic], 120);

      p.setTarget(Vital.systolic, 60);
      expect(p.vitals[Vital.systolic], 120); // diastolic is 120 now

      p.setTarget(Vital.diastolic, 40);
      p.setTarget(Vital.systolic, 60, over: const Duration(seconds: 10));
      expect(p.targetOf(Vital.systolic), 60);
    });

    test('diastolic never shows above systolic while the two move at different speeds', () {
      final p = Patient(); // 120/80
      p.setTarget(Vital.diastolic, 40, over: const Duration(minutes: 2));
      p.setTarget(Vital.systolic, 60);
      for (var second = 0; second < 120; second++) {
        expect(p.vitals[Vital.diastolic], lessThanOrEqualTo(p.vitals[Vital.systolic]), reason: 'at $second s');
        p.advance(const Duration(seconds: 1));
      }
      expect(p.vitals[Vital.systolic], 60);
      expect(p.vitals[Vital.diastolic], 40);
    });
  });

  group('Patient pause', () {
    test('pause freezes the clock and transitions', () {
      final p = Patient();
      p.setTarget(Vital.etco2, 18, over: const Duration(seconds: 20)); // from 38
      p.advance(const Duration(seconds: 10));
      p.pause();
      p.advance(const Duration(seconds: 100));
      expect(p.paused, isTrue);
      expect(p.elapsed, const Duration(seconds: 10));
      expect(p.vitals[Vital.etco2], closeTo(28, 1e-9));

      p.resume();
      p.advance(const Duration(seconds: 10));
      expect(p.vitals[Vital.etco2], 18);
    });

    test('pause and resume are logged once each', () {
      final p = Patient();
      p.pause();
      p.pause();
      p.resume();
      p.resume();
      expect(p.log.entries.map((e) => e.kind), [LogKind.paused, LogKind.resumed]);
    });
  });

  group('Patient log and notes', () {
    test('vital changes are logged with time, target and duration', () {
      final p = Patient();
      p.advance(const Duration(seconds: 12));
      p.setTarget(Vital.heartRate, 40, over: const Duration(seconds: 30));
      final e = p.log.entries.single;
      expect(e.kind, LogKind.vitalChange);
      expect(e.at, const Duration(seconds: 12));
      expect(e.vital, Vital.heartRate);
      expect(e.value, 40);
      expect(e.over, const Duration(seconds: 30));
    });

    test('a note keeps the time when "Note" was pressed', () {
      final p = Patient();
      p.advance(const Duration(seconds: 5));
      final pressedAt = p.elapsed;
      p.advance(const Duration(seconds: 10));
      p.setTarget(Vital.spo2, 90);
      p.addNote('  Started compressions ', at: pressedAt);

      final kinds = p.log.entries.map((e) => e.kind).toList();
      expect(kinds, [LogKind.note, LogKind.vitalChange]);
      expect(p.log.entries.first.text, 'Started compressions');
      expect(p.log.entries.first.at, const Duration(seconds: 5));
    });

    test('empty notes are ignored', () {
      final p = Patient();
      p.addNote('   ');
      expect(p.log.length, 0);
    });

    test('reset starts a new session', () {
      final p = Patient();
      p.setTarget(Vital.heartRate, 150, over: const Duration(seconds: 30));
      p.advance(_s);
      p.pause();
      p.addNote('x');
      p.reset();
      expect(p.vitals, VitalSigns.initial());
      expect(p.elapsed, Duration.zero);
      expect(p.paused, isFalse);
      expect(p.isMoving(Vital.heartRate), isFalse);
      expect(p.log.length, 0);
    });
  });

  group('SessionLog', () {
    test('keeps entries in time order', () {
      final log = SessionLog()
        ..add(const LogEntry.paused(Duration(seconds: 1)))
        ..add(const LogEntry.resumed(Duration(seconds: 3)))
        ..add(const LogEntry.note(Duration(seconds: 2), 'b'))
        ..add(const LogEntry.note(Duration(seconds: 3), 'c'));
      expect(log.entries.map((e) => e.at.inSeconds), [1, 2, 3, 3]);
      expect(log.entries.last.text, 'c'); // same time: insertion order
    });

    test('entries list is read-only', () {
      final log = SessionLog();
      expect(() => log.entries.add(const LogEntry.paused(Duration.zero)), throwsUnsupportedError);
    });
  });
}
