import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';

void main() {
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

  group('malformed messages throw FormatException', () {
    for (final bad in [
      'not json',
      '[1,2]',
      '{"type":"teleport"}',
      '{"type":"hello","version":1,"role":"toaster"}',
      '{"type":"hello","role":"monitor"}',
      '{"type":"state","seq":1,"paused":false,"elapsedMs":0}',
      '{"type":"state","seq":1,"paused":"no","elapsedMs":0,"vitals":{}}',
    ]) {
      test(bad, () => expect(() => LinkMessage.decode(bad), throwsFormatException));
    }
  });
}
