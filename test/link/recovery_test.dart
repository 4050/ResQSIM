import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/engine/vent_alarms.dart';
import 'package:resqsim/engine/ventilator.dart';
import 'package:resqsim/link/delivery_tracker.dart';
import 'package:resqsim/link/instructor_link.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim/link/remote_ventilator.dart';
import 'package:resqsim/link/ventilator_link.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/state/ventilator_controller.dart';
import 'package:resqsim_network/resqsim_network.dart';

void main() {
  testWidgets('newer sends do not postpone the missing receipt warning', (tester) async {
    final tracker = DeliveryTracker(LinkRole.monitor);
    tracker.sent(1, 0);
    tracker.accept(const AppliedMessage(LinkRole.monitor, 1, 0));
    for (var i = 1; i <= 3; i++) {
      tracker.sent(1, i);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(tracker.stalled, isTrue);
    tracker.accept(const AppliedMessage(LinkRole.monitor, 1, 3));
    expect(tracker.stalled, isFalse);
    tracker.dispose();
  });

  test('receipts are scoped to role, session and outstanding snapshots', () {
    final tracker = DeliveryTracker(LinkRole.monitor);
    addTearDown(tracker.dispose);
    tracker.sent(1, 4);
    tracker.sent(1, 5);
    tracker.accept(const AppliedMessage(LinkRole.ventilator, 1, 4));
    tracker.accept(const AppliedMessage(LinkRole.monitor, 0, 4));
    tracker.accept(const AppliedMessage(LinkRole.monitor, 1, 6));
    expect(tracker.confirmed, isNull);
    tracker.accept(const AppliedMessage(LinkRole.monitor, 1, 5));
    tracker.accept(const AppliedMessage(LinkRole.monitor, 1, 4));
    expect(tracker.confirmed, 5);
    tracker.reset();
    tracker.accept(const AppliedMessage(LinkRole.monitor, 1, 5));
    expect(tracker.confirmed, isNull);
    expect(() => LinkMessage.decode(const AppliedMessage(LinkRole.instructor, 1, 1).encode()), throwsFormatException);
    expect(() => LinkMessage.decode(const AppliedMessage(LinkRole.monitor, 1, -1).encode()), throwsFormatException);
  });

  testWidgets('ten stations resync independently after one shared outage', (tester) async {
    final stations = List.generate(10, (i) {
      final patient = PatientController();
      final vent = VentilatorController();
      final (a, b) = LoopbackTransport.pair();
      final (c, d) = LoopbackTransport.pair();
      final monitor = InstructorLink(patient, a);
      final screen = RemotePatient(b);
      final lung = VentilatorLink(patient, c);
      final machine = RemoteVentilator(vent, d);
      return (patient: patient, vent: vent, monitor: monitor, screen: screen, lung: lung, machine: machine, a: a, c: c);
    });
    await tester.pump();
    for (final (i, s) in stations.indexed) {
      s.patient.applyTargets({Vital.heartRate: 80.0 + i}, Duration.zero);
      s.lung.toggleAlarm(VentAlarm.lowVolume);
    }
    await tester.pump();
    for (final s in stations) {
      expect(s.monitor.delivery.confirmed, isNotNull);
      expect(s.lung.delivery.confirmed, isNotNull);
      s.a.setLinkUp(false);
      s.c.setLinkUp(false);
    }
    await tester.pump();
    for (final (i, s) in stations.indexed) {
      expect(s.vent.alarms.manual, contains(VentAlarm.lowVolume));
      expect(s.monitor.delivery.confirmed, isNull);
      expect(s.lung.delivery.confirmed, isNull);
      s.patient.applyTargets({Vital.heartRate: 110.0 + i}, Duration.zero);
      s.lung.setLung(LungParam.resistance, 20.0 + i);
      if (i.isEven) s.patient.togglePause();
      if (i.isOdd) s.lung.clearAlarms();
      expect(s.screen.vitals[Vital.heartRate], 80 + i);
      final (a, b) = LoopbackTransport.pair();
      final (c, d) = LoopbackTransport.pair();
      s.monitor.attach(a);
      s.screen.attach(b);
      s.lung.attach(c);
      s.machine.attach(d);
    }
    await tester.pump();
    for (final (i, s) in stations.indexed) {
      expect(s.screen.vitals[Vital.heartRate], 110 + i);
      expect(s.vent.lung.resistance, 20 + i);
      expect(s.vent.paused, i.isEven);
      expect(s.vent.alarms.manual.contains(VentAlarm.lowVolume), i.isEven);
      expect(s.monitor.delivery.roundTrip, isNotNull);
      expect(s.lung.delivery.roundTrip, isNotNull);
      s.monitor.transport.send(
        StateMessage(seq: 0, vitals: VitalSigns.initial(), paused: false, elapsed: Duration.zero).encode(),
      );
      s.lung.transport.send(LungMessage(seq: 0, lung: Lung.initial(), paused: false, session: 0).encode());
    }
    await tester.pump();
    for (final (i, s) in stations.indexed) {
      expect(s.screen.vitals[Vital.heartRate], 110 + i);
      expect(s.vent.lung.resistance, 20 + i);
      s.monitor.dispose();
      s.lung.dispose();
      s.machine.dispose();
      s.screen.dispose();
      s.patient.dispose();
      s.vent.dispose();
    }
  });
}
