import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/ventilator.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/remote_ventilator.dart';
import 'package:resqsim/link/ventilator_link.dart';
import 'package:resqsim/ui/patient_controller.dart';
import 'package:resqsim/ui/ventilator_controller.dart';

Future<void> _flush() async {
  for (var i = 0; i < 3; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late LoopbackTransport instructorEnd;
  late LoopbackTransport ventEnd;
  late PatientController patient;
  late VentilatorController vent;
  late VentilatorLink link;
  late RemoteVentilator remote;

  setUp(() {
    (instructorEnd, ventEnd) = LoopbackTransport.pair();
    patient = PatientController();
    vent = VentilatorController();
    link = VentilatorLink(patient, instructorEnd, heartbeat: const Duration(hours: 1));
    remote = RemoteVentilator(vent, ventEnd, reportEvery: const Duration(hours: 1));
  });

  tearDown(() {
    link.dispose();
    remote.dispose();
    vent.dispose();
    patient.dispose();
  });

  test('the instructor sees the ventilator and its settings', () async {
    await _flush();
    expect(link.ventilatorConnected, isTrue);
    expect(link.deviceConnected, isTrue);
    expect(link.status!.settings, VentSettings.initial());
    expect(link.status!.measurements, isNull);
  });

  test('lung changes on the instructor reach the ventilator at once', () async {
    link.setLung(LungParam.compliance, 25);
    link.setLung(LungParam.resistance, 30);
    await _flush();
    expect(vent.lung, const Lung(compliance: 25, resistance: 30));
  });

  test('the instructor pause stops the ventilator too', () async {
    patient.togglePause();
    await _flush();
    expect(vent.paused, isTrue);
    patient.togglePause();
    await _flush();
    expect(vent.paused, isFalse);
  });

  test('a new session on the instructor restarts the ventilator', () async {
    link.setLung(LungParam.compliance, 20);
    vent.editSetting(VentSetting.rate, 6);
    vent.confirm();
    vent.advance(const Duration(seconds: 3));
    await _flush();
    expect(vent.active[VentSetting.rate], 20);

    patient.reset();
    await _flush();
    expect(vent.active, VentSettings.initial());
    expect(vent.lung, Lung.initial());
    expect(link.lung, Lung.initial());
    expect(vent.elapsed, Duration.zero);
  });

  test('student settings and measurements come back to the instructor', () async {
    vent.editMode(VentMode.pcCmv);
    vent.confirm();
    await _flush();
    expect(link.status!.settings.mode, VentMode.pcCmv);

    // A few breaths, then the periodic report carries the measurements.
    for (var i = 0; i < 100; i++) {
      vent.advance(const Duration(milliseconds: 100));
    }
    await _flush();
    expect(link.status!.measurements, isNotNull);
    expect(link.status!.measurements!.peakPressure, greaterThan(vent.active[VentSetting.peep]));
  });

  test('after reconnecting both sides keep going on the new connection', () async {
    await _flush();
    instructorEnd.setLinkUp(false);
    await _flush();
    expect(link.ventilatorConnected, isFalse);
    expect(link.status, isNull);

    final (a, b) = LoopbackTransport.pair();
    link.attach(a);
    remote.attach(b);
    await _flush();
    expect(link.ventilatorConnected, isTrue);
    link.setLung(LungParam.resistance, 40);
    await _flush();
    expect(vent.lung.resistance, 40);
  });

  test('a monitor on a ventilator link is not taken for the ventilator', () async {
    final (a, b) = LoopbackTransport.pair();
    final l = VentilatorLink(patient, a, heartbeat: const Duration(hours: 1));
    b.send(const HelloMessage(role: LinkRole.monitor).encode());
    await _flush();
    expect(l.ventilatorConnected, isFalse);
    l.dispose();
  });
}
