import 'dart:convert';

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
  test('capnogram choice survives restore independently of targets and sensor state', () {
    final patient = PatientController();
    addTearDown(patient.dispose);
    patient.toggleFault(SignalFault.capnoOff);
    patient.setCapnoProfile(CapnoProfile.cleft);
    final restored = PatientController.fromSnapshot(patient.snapshot());
    addTearDown(restored.dispose);
    expect(restored.capnoProfile, CapnoProfile.cleft);
    expect(restored.faults, contains(SignalFault.capnoOff));
    for (final vital in Vital.values) {
      expect(restored.vitals[vital], VitalSigns.initial()[vital]);
    }
    restored.reset();
    expect(restored.capnoProfile, CapnoProfile.normal);
  });

  testWidgets('monitor rejects previous sessions and clock rollback without consuming sequence', (tester) async {
    final (sender, receiver) = LoopbackTransport.pair();
    final screen = RemotePatient(receiver);
    addTearDown(screen.dispose);
    final receipts = <int>[];
    final sub = sender.messages.listen((text) {
      final message = LinkMessage.decode(text);
      if (message is AppliedMessage) receipts.add(message.seq);
    });
    addTearDown(sub.cancel);
    void send(int session, int seq, int seconds, double hr) {
      sender.send(
        StateMessage(
          session: session,
          seq: seq,
          elapsed: Duration(seconds: seconds),
          paused: false,
          vitals: VitalSigns.initial().copyWith(Vital.heartRate, hr),
        ).encode(),
      );
    }

    send(2, 4, 10, 120);
    send(1, 99, 30, 20);
    send(2, 98, 9, 30);
    send(2, 5, 10, 110);
    await tester.pump();
    expect(screen.vitals[Vital.heartRate], 110);
    expect(receipts, [4, 5]);
    send(3, 6, 0, 75);
    await tester.pump();
    expect(screen.elapsed, Duration.zero);
    expect(screen.session, 3);
  });

  testWidgets('a stale lung update cannot reset trainee settings or block the next update', (tester) async {
    final (sender, receiver) = LoopbackTransport.pair();
    final vent = VentilatorController();
    final remote = RemoteVentilator(vent, receiver);
    addTearDown(vent.dispose);
    addTearDown(remote.dispose);
    void send(int session, int seq, double resistance) {
      sender.send(
        LungMessage(
          session: session,
          seq: seq,
          paused: false,
          lung: Lung.initial().withValue(LungParam.resistance, resistance),
        ).encode(),
      );
    }

    send(3, 1, 20);
    await tester.pump();
    vent.editMode(VentMode.pcCmv);
    vent.confirm();
    vent.editSetting(VentSetting.peep, 1);
    final draft = vent.draft;
    send(2, 100, 45);
    send(3, 2, 30);
    await tester.pump();
    expect(vent.active.mode, VentMode.pcCmv);
    expect(vent.draft, draft);
    expect(vent.lung.resistance, 30);
  });

  testWidgets('old ventilator reports cannot replace the new patient report', (tester) async {
    final (sender, receiver) = LoopbackTransport.pair();
    final patient = PatientController();
    final link = VentilatorLink(patient, sender);
    addTearDown(patient.dispose);
    addTearDown(link.dispose);
    patient.reset();
    void report(int session, int seq, bool standby) {
      final data = VentStatusMessage(seq: seq, settings: VentSettings.initial(), standby: standby).toJson();
      receiver.send(jsonEncode({...data, 'session': session}));
    }

    String legacy(int seq) => VentStatusMessage(seq: seq, settings: VentSettings.initial()).encode();
    receiver.send(legacy(2));
    await tester.pump();
    expect(link.status?.seq, 2);
    report(1, 3, false);
    receiver.send(legacy(98));
    report(0, 99, true);
    await tester.pump();
    expect(link.status?.seq, 3);
    report(1, 4, true);
    await tester.pump();
    expect(link.status?.seq, 4);
  });

  test('negative generation, sequence and elapsed time are malformed', () {
    final data = StateMessage(seq: 1, vitals: VitalSigns.initial(), paused: false, elapsed: Duration.zero).toJson();
    for (final key in ['session', 'seq', 'elapsedMs']) {
      expect(() => LinkMessage.decode(jsonEncode({...data, key: -1})), throwsFormatException);
    }
  });

  testWidgets('reset clears the old report until the ventilator confirms the new session', (tester) async {
    final (sender, receiver) = LoopbackTransport.pair();
    final patient = PatientController();
    final vent = VentilatorController();
    final link = VentilatorLink(patient, sender);
    final remote = RemoteVentilator(vent, receiver);
    addTearDown(patient.dispose);
    addTearDown(vent.dispose);
    addTearDown(link.dispose);
    addTearDown(remote.dispose);
    await tester.pump();
    expect(link.status?.session, 0);
    patient.reset();
    expect(link.status, isNull);
    await tester.pump();
    expect(link.status?.session, 1);
  });

  testWidgets('first missing receipt warns until a matching receipt arrives', (tester) async {
    final tracker = DeliveryTracker(LinkRole.monitor);
    addTearDown(tracker.dispose);
    tracker.sent(1, 4);
    await tester.pump(const Duration(seconds: 3));
    tracker.accept(const AppliedMessage(LinkRole.monitor, 0, 4));
    expect(tracker.stalled, isTrue);
    tracker.accept(const AppliedMessage(LinkRole.monitor, 1, 4));
    expect(tracker.stalled, isFalse);
  });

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
      s.patient.setCapnoProfile(CapnoProfile.values[i % CapnoProfile.values.length]);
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
      expect(s.screen.capnoProfile, CapnoProfile.values[i % CapnoProfile.values.length]);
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
