// End-to-end check of pairing by code in a real browser: two pairings in one
// page, real WebRTC and a real PeerJS relay. Needs a local PeerServer, so it
// only runs when asked:
//
//   npx peerjs --port 9000 --host 127.0.0.1 --key peerjs   (or PeerServer from npm "peer")
//   flutter test --platform chrome --dart-define=E2E_RELAY=ws://127.0.0.1:9000/peerjs?key=peerjs \
//     test/browser/code_pairing_browser_test.dart
@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/code_pairing.dart';
import 'package:resqsim/platform/link_platform.dart';
import 'package:resqsim/platform/relay_web.dart';

const _relay = String.fromEnvironment('E2E_RELAY');

Future<void> _until(bool Function() done, {int seconds = 20}) async {
  for (var i = 0; i < seconds * 20 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  test('instructor and monitor pair by code and exchange messages', () async {
    final instructor = CodePairing.instructor(
      connector: createPeerConnector()!,
      relay: PeerJsRelay(_relay),
      device: LinkRole.monitor,
    );
    final monitor = CodePairing.device(
      connector: createPeerConnector()!,
      relay: PeerJsRelay(_relay),
      myRole: LinkRole.monitor,
    );

    await instructor.start();
    expect(instructor.step, CodeStep.showingCode, reason: '${instructor.problem}');
    await monitor.start();
    expect(await monitor.submit(instructor.code!), isTrue);

    await _until(() => instructor.step == CodeStep.connected && monitor.step == CodeStep.connected);
    expect(instructor.step, CodeStep.connected, reason: '${instructor.problem}');
    expect(monitor.step, CodeStep.connected, reason: '${monitor.problem}');

    final got = <String>[];
    monitor.transport.messages.listen(got.add);
    instructor.transport.send('ping');
    await _until(() => got.isNotEmpty, seconds: 5);
    expect(got, ['ping']);

    instructor.dispose();
    monitor.dispose();
    await instructor.transport.close();
    await monitor.transport.close();
  }, skip: _relay.isEmpty ? 'set E2E_RELAY to run against a local PeerServer' : null);

  test('an unknown code is reported as not found', () async {
    final monitor = CodePairing.device(
      connector: createPeerConnector()!,
      relay: PeerJsRelay(_relay),
      myRole: LinkRole.monitor,
    );
    await monitor.start();
    await monitor.submit('000001');
    await _until(() => monitor.step == CodeStep.failed);
    expect(monitor.problem, CodeProblem.codeNotFound);
    monitor.dispose();
  }, skip: _relay.isEmpty ? 'set E2E_RELAY to run against a local PeerServer' : null);
}
