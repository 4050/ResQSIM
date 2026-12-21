import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/link/instructor_link.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim_network/resqsim_network.dart';

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  late LoopbackTransport instructorEnd;
  late LoopbackTransport monitorEnd;
  late PatientController controller;
  late InstructorLink link;
  late RemotePatient remote;

  setUp(() {
    (instructorEnd, monitorEnd) = LoopbackTransport.pair();
    controller = PatientController();
    link = InstructorLink(controller, instructorEnd, heartbeat: const Duration(hours: 1));
    remote = RemotePatient(monitorEnd);
  });

  tearDown(() {
    link.dispose();
    remote.dispose();
  });

  test('monitor receives the initial state and sees the instructor', () async {
    await _flush();
    expect(remote.hasState, isTrue);
    expect(remote.vitals, VitalSigns.initial());
    expect(link.monitorConnected, isTrue);
  });

  test('instructor changes reach the monitor', () async {
    controller.applyTargets({Vital.heartRate: 140, Vital.spo2: 85}, Duration.zero);
    await _flush();
    expect(remote.vitals[Vital.heartRate], 140);
    expect(remote.vitals[Vital.spo2], 85);
  });

  test('combined signal faults reach monitor and clear on reset', () async {
    controller.toggleFault(SignalFault.motion);
    controller.toggleFault(SignalFault.perfusion);
    await _flush();
    expect(remote.faults, {SignalFault.motion, SignalFault.perfusion});
    expect(remote.vitals, VitalSigns.initial());
    controller.reset();
    await _flush();
    expect(remote.session, 1);
    expect(remote.faults, isEmpty);
  });

  test('sensor switches are independent of patient values and pause', () async {
    controller.togglePause();
    for (final sensor in [
      SignalFault.ecgOff,
      SignalFault.plethOff,
      SignalFault.capnoOff,
      SignalFault.cuffOff,
      SignalFault.respirationOff,
    ]) {
      controller.toggleFault(sensor);
      await _flush();
      expect(remote.faults, {sensor});
      expect(remote.vitals, VitalSigns.initial());
      controller.toggleFault(sensor);
      await _flush();
      expect(remote.faults, isEmpty);
    }
  });

  test('pause reaches the monitor', () async {
    controller.togglePause();
    await _flush();
    expect(remote.paused, isTrue);
    controller.togglePause();
    await _flush();
    expect(remote.paused, isFalse);
  });

  test('monitor ignores older state messages', () async {
    controller.applyTargets({Vital.heartRate: 100}, Duration.zero);
    await _flush();
    final stale = StateMessage(
      seq: 1,
      vitals: VitalSigns.initial().copyWith(Vital.heartRate, 30),
      paused: false,
      elapsed: Duration.zero,
    );
    instructorEnd.send(stale.encode());
    await _flush();
    expect(remote.vitals[Vital.heartRate], 100);
  });

  test('malformed messages are ignored on both sides', () async {
    instructorEnd.send('garbage');
    monitorEnd.send('{"type":"teleport"}');
    await _flush();
    expect(remote.vitals, VitalSigns.initial());
    expect(link.monitorConnected, isTrue);
  });

  test('after the link drops, reconnecting resends the current state', () async {
    await _flush();
    instructorEnd.setLinkUp(false);
    controller.applyTargets({Vital.etco2: 20}, Duration.zero);
    await _flush();
    expect(remote.vitals[Vital.etco2], VitalSigns.initial()[Vital.etco2]);
    expect(remote.isConnected, isFalse);

    instructorEnd.setLinkUp(true);
    await _flush();
    await _flush();
    expect(remote.vitals[Vital.etco2], 20);
  });

  test('an incompatible monitor version is reported', () async {
    monitorEnd.send('{"type":"hello","version":99,"role":"monitor"}');
    await _flush();
    expect(link.versionMismatch, isTrue);
  });

  test('heartbeat resends state periodically', () async {
    link.dispose();
    link = InstructorLink(controller, instructorEnd, heartbeat: const Duration(milliseconds: 10));
    final before = instructorEnd.sent.length;
    await Future<void>.delayed(const Duration(milliseconds: 55));
    expect(instructorEnd.sent.length - before, greaterThanOrEqualTo(3));
  });

  test('remote patient time does not advance locally', () async {
    await _flush();
    remote.advance(const Duration(seconds: 10));
    expect(remote.elapsed, Duration.zero);
  });

  test('after reconnecting both sides keep going on the new connection', () async {
    controller.applyTargets({Vital.heartRate: 120}, Duration.zero);
    await _flush();
    instructorEnd.setLinkUp(false);
    await _flush();
    expect(link.monitorConnected, isFalse);
    expect(remote.isConnected, isFalse);
    expect(remote.vitals[Vital.heartRate], 120, reason: 'the last state stays on screen');

    final (newInstructor, newMonitor) = LoopbackTransport.pair();
    link.attach(newInstructor);
    remote.attach(newMonitor);
    await _flush();
    await _flush();
    expect(link.transport, same(newInstructor));
    expect(link.monitorConnected, isTrue, reason: 'the monitor said hello again');
    expect(remote.isConnected, isTrue);

    controller.applyTargets({Vital.heartRate: 90}, Duration.zero);
    await _flush();
    expect(remote.vitals[Vital.heartRate], 90);

    // The old connection no longer matters.
    oldEndsIgnored(instructorEnd, monitorEnd);
    await _flush();
    expect(remote.vitals[Vital.heartRate], 90);
  });
}

/// Messages on the old ends after reconnecting must not reach anyone.
void oldEndsIgnored(LoopbackTransport a, LoopbackTransport b) {
  a.setLinkUp(true);
  a.send(
    StateMessage(
      seq: 999,
      vitals: VitalSigns.initial().copyWith(Vital.heartRate, 30),
      paused: false,
      elapsed: Duration.zero,
    ).encode(),
  );
}
