import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/link_watch.dart';

void main() {
  const second = Duration(seconds: 1);

  testWidgets('Only the silent pair expires, even if WebRTC remains open', (tester) async {
    final (a, b) = LoopbackTransport.pair();
    final (c, d) = LoopbackTransport.pair();
    final lost = <String>[];
    final monitor = LinkWatch(b, false, lost.add);
    final instructor = LinkWatch(a, true, lost.add);
    final ventilator = LinkWatch(d, false, lost.add);
    final other = LinkWatch(c, true, lost.add);
    await tester.pump();
    expect(b.sent, hasLength(1));
    monitor.dispose();
    for (var i = 0; i < 3; i++) {
      b.send(b.sent.first);
      await tester.pump(second);
    }
    expect(a.isConnected, isTrue);
    expect(lost, hasLength(1));
    expect(lost.single, (LinkMessage.decode(a.sent.first) as ProbeMessage).route);
    expect(d.sent.length, greaterThan(2));
    instructor.dispose();
    other.dispose();
    ventilator.dispose();
  });

  testWidgets('A device detects a silent instructor and ignores malformed probes', (tester) async {
    final (a, b) = LoopbackTransport.pair();
    final lost = <String>[];
    final device = LinkWatch(b, false, lost.add);
    final instructor = LinkWatch(a, true, lost.add);
    await tester.pump();
    instructor.dispose();
    a.send('{"type":"probe","kind":"ping"}');
    await tester.pump(const Duration(seconds: 3));
    expect(lost, hasLength(1));
    device.dispose();
  });

  testWidgets('Older versions and intentional departures do not trigger recovery', (tester) async {
    final lost = <String>[];
    final (a, b) = LoopbackTransport.pair();
    final instructor = LinkWatch(a, true, lost.add);
    await tester.pump(const Duration(seconds: 7));
    b.setLinkUp(false);
    await tester.pump();
    instructor.dispose();
    final (c, d) = LoopbackTransport.pair();
    final remote = LinkWatch(d, false, lost.add);
    final local = LinkWatch(c, true, lost.add);
    await tester.pump();
    remote.dispose(leaving: true);
    await tester.pump();
    c.setLinkUp(false);
    await tester.pump();
    expect(lost, isEmpty);
    local.dispose();
  });
}
