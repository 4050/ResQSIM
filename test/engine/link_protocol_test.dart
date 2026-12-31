import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

void main() {
  test('Probe validation rejects unrelated versions, invalid routes and replayable zero sequences', () {
    final probe = ProbeMessage('ping', 'a' * 32, 1);
    expect(LinkMessage.decode(probe.encode()), isA<ProbeMessage>());
    for (final change in [
      {'version': 0},
      {'kind': 'unknown'},
      {'route': '123456'},
      {'seq': 0},
      {'seq': 1.5},
      {'kind': 'leave'},
    ]) {
      expect(() => LinkMessage.decode(jsonEncode({...probe.toJson(), ...change})), throwsFormatException);
    }
  });

  test('hello round-trips and checks the version', () {
    const hello = HelloMessage(role: LinkRole.monitor);
    final back = LinkMessage.decode(hello.encode()) as HelloMessage;
    expect(back.role, LinkRole.monitor);
    expect(back.isCompatible, isTrue);

    final old = LinkMessage.decode('{"type":"hello","version":0,"role":"instructor"}') as HelloMessage;
    expect(old.isCompatible, isFalse);
    expect(old.role, LinkRole.instructor);
  });

  test('state round-trips all vitals, pause and time', () {
    final vitals = VitalSigns.initial().copyWith(Vital.heartRate, 132.5).copyWith(Vital.spo2, 84);
    final msg = StateMessage(seq: 7, vitals: vitals, paused: true, elapsed: const Duration(seconds: 95));
    final back = LinkMessage.decode(msg.encode()) as StateMessage;
    expect(back.seq, 7);
    expect(back.vitals, vitals);
    expect(back.paused, isTrue);
    expect(back.elapsed, const Duration(seconds: 95));
  });

  test('remote values are clamped to slider limits', () {
    final json = StateMessage(seq: 1, vitals: VitalSigns.initial(), paused: false, elapsed: Duration.zero).toJson();
    (json['vitals'] as Map)['heartRate'] = 999.0;
    final back = LinkMessage.decode(jsonEncode(json)) as StateMessage;
    expect(back.vitals[Vital.heartRate], Vital.heartRate.max);
  });

  test('lung round-trips and is clamped to the panel limits', () {
    const msg = LungMessage(seq: 3, lung: Lung(compliance: 30, resistance: 20), paused: true, session: 2);
    final back = LinkMessage.decode(msg.encode()) as LungMessage;
    expect(back.seq, 3);
    expect(back.lung, const Lung(compliance: 30, resistance: 20));
    expect(back.paused, isTrue);
    expect(back.session, 2);

    final json = msg.toJson()..['compliance'] = 1000;
    final clamped = LinkMessage.decode(jsonEncode(json)) as LungMessage;
    expect(clamped.lung.compliance, LungParam.compliance.max);
  });

  test('ventilator status round-trips settings and measurements', () {
    final settings = VentSettings.initial()
        .withMode(VentMode.pcCmv)
        .withValue(VentSetting.inspPressure, 22)
        .withValue(VentSetting.inspTime, 1.2);
    const m = BreathMeasurements(
      peakPressure: 27,
      plateauPressure: 25,
      meanPressure: 11.5,
      peep: 5,
      totalPeep: 6,
      exhaledVolume: 480,
      minuteVolume: 6.7,
      rate: 14,
    );
    final back = LinkMessage.decode(
      VentStatusMessage(seq: 4, settings: settings, measurements: m).encode(),
    ) as VentStatusMessage;
    expect(back.seq, 4);
    expect(back.settings, settings);
    expect(back.measurements!.peakPressure, 27);
    expect(back.measurements!.totalPeep, 6);
    expect(back.measurements!.minuteVolume, 6.7);

    final none = LinkMessage.decode(VentStatusMessage(seq: 0, settings: settings).encode()) as VentStatusMessage;
    expect(none.measurements, isNull);
  });

  group('malformed messages throw FormatException', () {
    for (final bad in [
      'not json',
      '[1,2]',
      '{"type":"teleport"}',
      '{"type":"hello","version":1,"role":"toaster"}',
      '{"type":"hello","role":"monitor"}',
      '{"type":"state","seq":1,"paused":false,"elapsedMs":0}',
      '{"type":"state","seq":1,"paused":"no","elapsedMs":0,"vitals":{}}',
      '{"type":"lung","seq":1,"compliance":50,"paused":false,"session":0}',
      '{"type":"lung","seq":1,"compliance":50,"resistance":10,"paused":0,"session":0}',
      '{"type":"vent","seq":1,"mode":"hfov","settings":{}}',
      '{"type":"vent","seq":1,"mode":"vcCmv","settings":{"rate":14}}',
      '{"type":"vent","seq":1,"mode":"vcCmv","settings":{"tidalVolume":500,"inspPressure":15,"rate":14,"peep":5,"inspTime":1,"fio2":40},"measured":7}',
    ]) {
      test(bad, () => expect(() => LinkMessage.decode(bad), throwsFormatException));
    }
  });
}
