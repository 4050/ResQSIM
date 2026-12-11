import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/relay_payload.dart';
import 'package:resqsim/link/signal_codec.dart';

import 'fakes.dart';

void main() {
  test('an offer is wrapped the way the PeerJS cloud accepts it', () {
    final code = fakeCode(SignalType.offer, LinkRole.monitor);
    final p = wrapRelayPayload(code, 'dc_test');
    final sdp = p['sdp']! as Map;
    expect(sdp['type'], 'offer');
    expect(sdp['sdp'], startsWith('v=0\r\n'));
    expect(sdp['sdp'], contains('a=ice-ufrag:abcd'));
    expect(p['type'], 'data');
    expect(p['connectionId'], 'dc_test');
    expect(p['label'], 'resqsim');
    expect(p['reliable'], isTrue);
    expect(p['serialization'], 'raw');
    // The full SDP describes the same connection as the code.
    final again = Signal.fromSdp(sdp['sdp'] as String, SignalType.offer, LinkRole.monitor);
    expect(again.encode(), code);
  });

  test('an answer carries an answer SDP and no data-channel fields', () {
    final code = fakeCode(SignalType.answer, LinkRole.instructor);
    final p = wrapRelayPayload(code, 'dc_test');
    expect((p['sdp']! as Map)['type'], 'answer');
    expect(p.containsKey('label'), isFalse);
  });

  test('the code comes back out after a JSON round trip', () {
    final code = fakeCode(SignalType.offer, LinkRole.monitor);
    final json = jsonDecode(jsonEncode(wrapRelayPayload(code, 'dc_x')));
    expect(unwrapRelayPayload(json), code);
  });

  test('plain strings pass, anything else is not ours', () {
    expect(unwrapRelayPayload('RQS1|x'), 'RQS1|x');
    expect(unwrapRelayPayload(null), isNull);
    expect(unwrapRelayPayload({'sdp': 'x'}), isNull);
    expect(unwrapRelayPayload({'metadata': 'x'}), isNull);
    expect(unwrapRelayPayload(42), isNull);
  });

  test('only connection codes can be wrapped', () {
    expect(() => wrapRelayPayload('hello', 'dc_x'), throwsFormatException);
  });
}
