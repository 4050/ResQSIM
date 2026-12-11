import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/signal_codec.dart';

// Shaped like a Safari offer after ICE gathering (values made up).
const _safariOffer =
    'v=0\r\n'
    'o=- 4611731400430051336 2 IN IP4 127.0.0.1\r\n'
    's=-\r\n'
    't=0 0\r\n'
    'a=group:BUNDLE 0\r\n'
    'a=extmap-allow-mixed\r\n'
    'a=msid-semantic: WMS\r\n'
    'm=application 51234 UDP/DTLS/SCTP webrtc-datachannel\r\n'
    'c=IN IP4 192.168.1.23\r\n'
    'a=candidate:842163049 1 udp 2122260223 192.168.1.23 51234 typ host generation 0 network-id 1\r\n'
    'a=candidate:842163050 1 udp 2122194687 3f9c2a1e-6b2d-4c11-9e1a-2f1c0b7d1a22.local 51235 typ host generation 0\r\n'
    'a=candidate:1510613869 1 tcp 1518280447 192.168.1.23 9 typ host tcptype active generation 0\r\n'
    'a=candidate:999 1 udp 2122129151 fd00::1 51236 typ host generation 0\r\n'
    'a=candidate:2 1 udp 41885439 203.0.113.9 3478 typ relay raddr 0.0.0.0 rport 0\r\n'
    'a=ice-ufrag:Xy3k\r\n'
    'a=ice-pwd:asd88fgpdd777uzjYhagZg7J\r\n'
    'a=ice-options:trickle\r\n'
    'a=fingerprint:sha-256 7B:8B:F0:65:5F:78:E2:51:3B:AC:6F:F3:3F:46:1B:35:DC:B8:5F:64:1A:24:C2:43:F0:A1:58:D0:A1:2C:19:08\r\n'
    'a=setup:actpass\r\n'
    'a=mid:0\r\n'
    'a=sctp-port:5000\r\n'
    'a=max-message-size:262144\r\n';

void main() {
  test('extracts credentials, fingerprint and all UDP candidates with their type', () {
    final s = Signal.fromSdp(_safariOffer, SignalType.offer, LinkRole.monitor);
    expect(s.ufrag, 'Xy3k');
    expect(s.pwd, 'asd88fgpdd777uzjYhagZg7J');
    expect(s.fingerprint.length, 32);
    expect(s.fingerprint.first, 0x7B);
    // Only TCP is dropped; IPv6 stays, relayed (TURN) addresses are marked.
    expect(s.candidates, [
      '192.168.1.23:51234',
      '3f9c2a1e-6b2d-4c11-9e1a-2f1c0b7d1a22.local:51235',
      'fd00::1:51236',
      '203.0.113.9:3478/r',
    ]);
  });

  test('code is short enough for an easy QR and round-trips', () {
    final s = Signal.fromSdp(_safariOffer, SignalType.offer, LinkRole.ventilator);
    final code = s.encode();
    expect(code, startsWith('RQS1|o|ventilator|'));
    expect(code.length, lessThan(260));

    final back = Signal.decode(code);
    expect(back.type, SignalType.offer);
    expect(back.role, LinkRole.ventilator);
    expect(back.ufrag, s.ufrag);
    expect(back.pwd, s.pwd);
    expect(back.fingerprint, s.fingerprint);
    expect(back.candidates, s.candidates);
  });

  test('rebuilt SDP carries everything the peer needs', () {
    final s = Signal.decode(Signal.fromSdp(_safariOffer, SignalType.answer, LinkRole.monitor).encode());
    final sdp = s.toSdp();
    expect(sdp, contains('m=application 9 UDP/DTLS/SCTP webrtc-datachannel'));
    expect(sdp, contains('a=ice-ufrag:Xy3k'));
    expect(sdp, contains('a=ice-pwd:asd88fgpdd777uzjYhagZg7J'));
    expect(
      sdp,
      contains(
        'a=fingerprint:sha-256 7B:8B:F0:65:5F:78:E2:51:3B:AC:6F:F3:3F:46:1B:35:DC:B8:5F:64:1A:24:C2:43:F0:A1:58:D0:A1:2C:19:08',
      ),
    );
    expect(sdp, contains('a=setup:active'));
    expect(sdp, contains('192.168.1.23 51234 typ host generation'));
    expect(sdp, contains('fd00::1 51236 typ host'));
    expect(sdp, contains('203.0.113.9 3478 typ relay raddr 0.0.0.0 rport 0'));
    expect(sdp, endsWith('\r\n'));

    // And it parses back to the same signal.
    final again = Signal.fromSdp(sdp, SignalType.answer, LinkRole.monitor);
    expect(again.encode(), s.encode());
  });

  test('public (STUN) addresses keep their type and rank below local ones', () {
    final withSrflx = _safariOffer.replaceFirst(
      'a=ice-ufrag',
      'a=candidate:7 1 udp 1686052607 91.201.246.112 31102 typ srflx raddr 0.0.0.0 rport 0 generation 0\r\na=ice-ufrag',
    );
    final s = Signal.fromSdp(withSrflx, SignalType.offer, LinkRole.monitor);
    expect(s.candidates, contains('91.201.246.112:31102/s'));
    final lines = Signal.decode(s.encode()).toSdp().split('\r\n').where((l) => l.startsWith('a=candidate')).toList();
    int priority(String l) => int.parse(l.split(' ')[3]);
    final host = lines.firstWhere((l) => l.contains('typ host'));
    final srflx = lines.firstWhere((l) => l.contains('typ srflx'));
    final relay = lines.firstWhere((l) => l.contains('typ relay'));
    expect(priority(host), greaterThan(priority(srflx)));
    expect(priority(srflx), greaterThan(priority(relay)));
    expect(priority(host), lessThan(1 << 31), reason: 'ICE priorities are 32-bit');
  });

  test('offer SDP uses actpass', () {
    final s = Signal.fromSdp(_safariOffer, SignalType.offer, LinkRole.monitor);
    expect(s.toSdp(), contains('a=setup:actpass'));
  });

  test('SDP without credentials or candidates is rejected', () {
    expect(() => Signal.fromSdp('v=0\r\n', SignalType.offer, LinkRole.monitor), throwsFormatException);
    final noCandidates = _safariOffer.split('\r\n').where((l) => !l.startsWith('a=candidate')).join('\r\n');
    expect(() => Signal.fromSdp(noCandidates, SignalType.offer, LinkRole.monitor), throwsFormatException);
  });

  group('foreign or broken codes are rejected', () {
    for (final bad in [
      'https://example.com',
      'RQS2|o|monitor|a|b|AAAA|1.2.3.4:5',
      'RQS1|x|monitor|a|b|AAAA|1.2.3.4:5',
      'RQS1|o|toaster|a|b|AAAA|1.2.3.4:5',
      'RQS1|o|monitor|a|b|AAAA|1.2.3.4:5',
      'RQS1|o|monitor|a|b|e4vwZV944lE7rG_zP0YbNdy4X2QaJMJD8KFY0KEsGQg|',
      'RQS1|o|monitor|a|b|e4vwZV944lE7rG_zP0YbNdy4X2QaJMJD8KFY0KEsGQg|1.2.3.4:x',
      'RQS1|o|monitor|a|b|e4vwZV944lE7rG_zP0YbNdy4X2QaJMJD8KFY0KEsGQg|1.2.3.4:5/x',
      'RQS1|o|monitor|a|b|e4vwZV944lE7rG_zP0YbNdy4X2QaJMJD8KFY0KEsGQg|1.2.3.4:70000',
    ]) {
      test(bad, () => expect(() => Signal.decode(bad), throwsFormatException));
    }
  });
}
