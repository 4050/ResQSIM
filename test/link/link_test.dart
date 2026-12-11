import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/link/instructor_link.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim/ui/patient_controller.dart';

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
    await _flush(); // let the normal handshake finish first
    await _flush();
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

  test('monitor says hello again when the instructor greets it', () async {
    await _flush();
    await _flush();
    final hellos = monitorEnd.sent.where((m) => LinkMessage.decode(m) is HelloMessage).length;
    expect(hellos, greaterThanOrEqualTo(2));
    expect(link.monitorConnected, isTrue);
  });
}
