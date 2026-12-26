import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/vent_alarms.dart';
import 'package:resqsim/engine/ventilator.dart';
import 'package:resqsim/link/remote_ventilator.dart';
import 'package:resqsim/link/ventilator_link.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/state/ventilator_controller.dart';
import 'package:resqsim_network/resqsim_network.dart';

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

  test('checkpoint freezes instructor lung and alarm controls independently of the bedside', () {
    link.setLung(LungParam.compliance, 25);
    link.toggleFault(VentFault.kink);
    link.toggleAlarm(VentAlarm.highPressure);
    final saved = link.snapshot();
    link.clearAlarms();
    link.setLung(LungParam.compliance, 40);
    expect(saved.lung.compliance, 25);
    expect(saved.lung.fault, VentFault.kink);
    expect(saved.manualAlarms, {VentAlarm.highPressure});
    expect(() => saved.manualAlarms.clear(), throwsUnsupportedError);
  });

  test('a restored instructor sends one complete update and retains confirmed and pending edits', () async {
    await _flush();
    vent.editMode(VentMode.pcCmv);
    vent.confirm();
    vent.editSetting(VentSetting.peep, 1);
    final active = vent.active;
    final draft = vent.draft;
    expect(vent.hasDraft, isTrue);
    instructorEnd.setLinkUp(false);
    await _flush();
    link.setLung(LungParam.compliance, 25);
    link.setLung(LungParam.resistance, 30);
    link.setLung(LungParam.leak, 15);
    link.toggleFault(VentFault.obstruction);
    link.toggleAlarm(VentAlarm.lowMinute);
    patient.togglePause();
    final saved = patient.snapshot();
    final restored = PatientController.fromSnapshot(saved);
    addTearDown(restored.dispose);
    final (a, b) = LoopbackTransport.pair();
    final replacement = VentilatorLink(restored, a);
    addTearDown(replacement.dispose);
    final updates = <(Lung, bool, Set<VentAlarm>)>[];
    vent.addListener(() => updates.add((vent.lung, vent.paused, vent.alarms.manual)));
    remote.attach(b);
    await _flush();
    expect(updates, hasLength(1));
    expect(updates.single.$1, saved.lung);
    expect(updates.single.$2, isTrue);
    expect(updates.single.$3, {VentAlarm.lowMinute});
    expect(vent.active, active);
    expect(vent.draft, draft);
    final elapsed = vent.elapsed;
    vent.advance(const Duration(seconds: 5));
    expect(vent.elapsed, elapsed);
    replacement.clearAlarms();
    replacement.setLung(LungParam.resistance, 20);
    await _flush();
    expect(vent.alarms.manual, isEmpty);
    expect(vent.lung.resistance, 20);
    expect(vent.paused, isTrue);
    expect(vent.draft, draft);
    restored.togglePause();
    await _flush();
    expect(vent.paused, isFalse);
    expect(vent.active, active);
    expect(vent.draft, draft);
  });

  test('only a new session clears instructor controls and repeated inputs are idempotent', () async {
    await _flush();
    link.setLung(LungParam.resistance, 35);
    link.toggleFault(VentFault.kink);
    link.toggleAlarm(VentAlarm.highPressure);
    final checkpoint = patient.snapshot();
    link.setLung(LungParam.resistance, 35);
    expect(patient.state.sequence, checkpoint.state.sequence);
    final (a, b) = LoopbackTransport.pair();
    link.attach(a);
    remote.attach(b);
    await _flush();
    expect(vent.lung, checkpoint.lung);
    expect(vent.alarms.manual, checkpoint.manualAlarms);
    patient.reset();
    await _flush();
    expect(patient.lung, Lung.initial());
    expect(patient.manualAlarms, isEmpty);
    expect(vent.lung, Lung.initial());
    expect(vent.alarms.manual, isEmpty);
    expect(checkpoint.manualAlarms, {VentAlarm.highPressure});
  });

  test('Remote alarms are independent, acknowledged and reset without changing measurements', () async {
    await _flush();
    final baseline = vent.lung;
    for (final alarm in VentAlarms.manualChoices) {
      link.toggleAlarm(alarm);
      await _flush();
      expect(link.status!.manual, link.manual);
      expect(vent.alarms.active, link.manual);
    }
    expect(vent.lung, baseline);
    expect(vent.alarms.history.length, 4);
    link.toggleAlarm(VentAlarm.disconnect);
    await _flush();
    expect(vent.alarms.active, isNot(contains(VentAlarm.disconnect)));
    expect(vent.pressureAlarm, isTrue);
    link.clearAlarms();
    await _flush();
    expect(vent.alarms.active, isEmpty);
    expect(vent.alarms.history.length, 8);
    link.toggleAlarm(VentAlarm.lowVolume);
    await _flush();
    patient.reset();
    await _flush();
    expect(link.manual, isEmpty);
    expect(vent.alarms.active, isEmpty);
  });

  test('Clearing a forced alarm leaves threshold alarms and standby intact', () async {
    await _flush();
    vent.adjustAlarm(VentAlarm.highPressure, -25);
    vent.advance(const Duration(seconds: 6));
    expect(vent.pressureAlarm, isTrue);
    link.toggleAlarm(VentAlarm.highPressure);
    await _flush();
    link.clearAlarms();
    await _flush();
    expect(vent.pressureAlarm, isTrue);
    vent.setStandby(true);
    link.toggleAlarm(VentAlarm.lowVolume);
    await _flush();
    expect(vent.alarms.active, isEmpty);
  });

  test('Airway faults propagate independently of baseline settings', () async {
    await _flush();
    for (final fault in VentFault.values) {
      link.toggleFault(fault);
      await _flush();
      expect(vent.lung.fault, fault);
      vent.advance(const Duration(seconds: 10));
      expect(vent.measurements!.peakPressure.isFinite, isTrue);
      link.toggleFault(fault);
      await _flush();
      expect(vent.lung, Lung.initial());
    }
  });
  test('Oxygen boost overrides confirmed oxygen and preserves later edits', () async {
    await _flush();
    vent.toggleBoost();
    await _flush();
    expect(link.status!.settings[VentSetting.fio2], 100);
    vent.editSetting(VentSetting.fio2, 2);
    vent.confirm();
    vent.togglePause();
    vent.advance(const Duration(seconds: 121));
    expect(vent.boostSeconds, 120);
    vent.togglePause();
    vent.advance(const Duration(minutes: 2));
    expect(vent.active, vent.draft);
    expect(vent.boostSeconds, 0);
  });
  test('Manual breath starts during expiration and retains loop reference', () {
    vent.manualBreath();
    expect(vent.ventilator.breathCount, 0);
    vent.advance(const Duration(seconds: 2));
    vent.manualBreath();
    expect(vent.ventilator.breathCount, 1);
    expect(vent.ventilator.inInspiration, isTrue);
    vent.toggleReference();
    final saved = vent.lastLoop;
    vent.advance(const Duration(seconds: 6));
    expect(vent.reference, same(saved));
  });
  test('Disconnect, apnea, silence and alarm log follow simulation time', () {
    vent.setLung(LungParam.leak, 100);
    vent.toggleMute();
    vent.advance(const Duration(seconds: 21));
    expect(vent.muteSeconds, 99);
    expect(vent.alarms.active, containsAll([VentAlarm.disconnect, VentAlarm.apnea]));
    vent.setLung(LungParam.leak, 0);
    vent.advance(const Duration(seconds: 1));
    expect(vent.alarms.active, isEmpty);
    expect(vent.alarms.history.length, 4);
    vent.reset();
    expect(vent.alarms.history, isEmpty);
  });
  test('standby, pause and restart remain independent across devices', () async {
    await _flush();
    vent.advance(const Duration(seconds: 6));
    expect(vent.lastLoop, isNotEmpty);
    expect(vent.lastLoop.any((v) => v.flow < 0), isTrue);
    expect(vent.lastLoop.any((v) => v.flow > 0), isTrue);
    vent.adjustLimit(true, -30);
    vent.adjustLimit(false, 40);
    expect(vent.pressureAlarm, isTrue);
    expect(vent.volumeAlarm, isTrue);
    vent.setStandby(true);
    await _flush();
    expect(link.status!.standby, isTrue);
    expect(link.status!.measurements, isNull);
    expect(vent.lastLoop, isEmpty);
    expect(vent.pressureAlarm, isFalse);
    final at = vent.elapsed;
    vent.advance(const Duration(seconds: 5));
    expect(vent.elapsed, at);
    patient.togglePause();
    await _flush();
    expect(vent.paused, isTrue);
    vent.setStandby(false);
    await _flush();
    expect(link.status!.standby, isFalse);
    expect(vent.paused, isTrue);
    patient.togglePause();
    await _flush();
    vent.advance(const Duration(seconds: 6));
    expect(vent.lastLoop, isNotEmpty);
    patient.reset();
    await _flush();
    expect(vent.lastLoop, isEmpty);
    expect(vent.highPressure, 40);
  });

  test('Circuit fault persists across reconnect and clears on reset', () async {
    await _flush();
    vent.hold(BreathHold.inspiration);
    link.setLung(LungParam.leak, 100);
    await _flush();
    expect(vent.lung.disconnected, isTrue);
    expect(vent.ventilator.requested, isNull);
    vent.advance(const Duration(seconds: 30));
    expect(vent.measurements, isNull);
    expect(vent.lastLoop, isEmpty);
    final (a, b) = LoopbackTransport.pair();
    link.attach(a);
    remote.attach(b);
    await _flush();
    expect(vent.lung.disconnected, isTrue);
    link.setLung(LungParam.leak, 30);
    link.setLung(LungParam.resistance, 20);
    await _flush();
    expect(vent.lung.leak, 30);
    vent.advance(const Duration(seconds: 6));
    expect(vent.measurements!.exhaledVolume, lessThan(360));
    patient.reset();
    await _flush();
    expect(vent.lung.leak, 0);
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
