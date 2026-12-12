import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/qr_payload.dart';
import 'package:resqsim/link/signal_codec.dart';

import 'fakes.dart';

void main() {
  test('Room links keep leading zeroes and exclude unrelated URLs and query parameters', () {
    final base = Uri.parse('https://training.example/app/?debug=1');
    final link = roomInvitation(base, '012345');
    expect(link, 'https://training.example/app/#room=012345');
    expect(readInvitation(base, link), '012345');
    for (final bad in [
      '012345',
      link.replaceFirst('https:', 'http:'),
      link.replaceFirst('training', 'other'),
      link.replaceFirst('/app/', '/'),
      link.replaceFirst('012345', '12345'),
      '$link&extra=1',
    ]) {
      expect(readInvitation(base, bad), isNull);
    }
  });
  test('A direct answer must match role, direction, challenge and local ICE format', () {
    final nonce = newChallenge();
    const role = LinkRole.monitor;
    final offer = offlinePayload(nonce, fakeCode(SignalType.offer, role));
    final answer = offlinePayload(nonce, fakeCode(SignalType.answer, role));
    expect(readOffline(offer, role).challenge, nonce);
    expect(readOffline(answer, role, expectedChallenge: nonce).signal.type, SignalType.answer);
    expect(() => readOffline(answer, role), throwsFormatException);
    expect(() => readOffline(answer, role, expectedChallenge: newChallenge()), throwsFormatException);
    expect(() => readOffline(offer, LinkRole.ventilator), throwsFormatException);
    for (final bad in [
      'x' * 1500,
      'bad',
      offer.replaceFirst('abcd', 'a\nbcd'),
      '${offer}/s',
      offer.replaceFirst('5000', '70000'),
    ]) {
      expect(() => readOffline(bad, role), throwsFormatException);
    }
  });
}
