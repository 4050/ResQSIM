import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/code_pairing.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/pairing_room.dart';
import 'package:resqsim/link/signal_codec.dart';

import 'fakes.dart';

void main() {
  const roles = {LinkRole.monitor, LinkRole.ventilator};
  late FakeRelayHub hub;
  late FakeRelay relay;
  late PairingRoom room;
  late List<FakeConnector> peers;
  late Map<LinkRole, LinkTransport> joined;
  late List<String> joinedCodes;

  setUp(() {
    hub = FakeRelayHub();
    relay = hub.channel();
    peers = [];
    joined = {};
    joinedCodes = [];
    room = PairingRoom(
      relay: relay,
      connector: () {
        final peer = FakeConnector(LoopbackTransport.pair().$1);
        peers.add(peer);
        return peer;
      },
      onJoined: (role, transport, code) {
        joinedCodes.add(code);
        joined[role] = transport;
      },
    );
  });
  tearDown(() => room.dispose());

  Future<FakeRelay> offer(LinkRole role, String name) async {
    final sender = hub.channel();
    await sender.open(name);
    sender.send(instructorRelayId(room.code!), 'OFFER', fakeCode(SignalType.offer, role));
    return sender;
  }

  testWidgets('One code routes concurrent offers to separate channels and rejects duplicate roles', (tester) async {
    await room.open(roles);
    await tester.pump();
    final code = room.code!;
    expect(CodePairing.normalize(code), code);
    await Future.wait([offer(LinkRole.ventilator, 'v'), offer(LinkRole.monitor, 'm')]);
    await tester.pump();
    expect(relay.sent.map((e) => e.$1), unorderedEquals(['v', 'm']));
    peers.last.linkUp();
    await tester.pump();
    expect(joined.keys, [LinkRole.ventilator]);
    expect(room.code, code);
    expect(relay.closed, isFalse);
    await offer(LinkRole.ventilator, 'duplicate');
    await tester.pump();
    expect(relay.sent, hasLength(2));
    peers.first.linkUp();
    await tester.pump();
    expect(joined.keys, unorderedEquals(roles));
    expect(joinedCodes, [code, code]);
    expect(joined[LinkRole.monitor], same(peers.first.transport));
    expect(joined[LinkRole.ventilator], same(peers.last.transport));
    expect(relay.closed, isTrue);
    expect(room.code, isNull);
    expect(peers.every((p) => !p.calls.contains('close')), isTrue);
  });

  testWidgets('Relay loss leaves the connected monitor alone and releases the unused slot', (tester) async {
    await room.open(roles);
    await offer(LinkRole.monitor, 'm');
    await tester.pump();
    peers.first.linkUp();
    await tester.pump();
    relay.drop();
    await tester.pump();
    expect(room.problem, CodeProblem.noInternet);
    expect(room.code, isNull);
    expect(joined[LinkRole.monitor]!.isConnected, isTrue);
    expect(peers.first.calls, isNot(contains('close')));
    expect(peers.last.calls, contains('close'));
  });

  testWidgets('A timed out role can retry on the same registration', (tester) async {
    await room.open({LinkRole.monitor});
    final code = room.code;
    await offer(LinkRole.monitor, 'm');
    await tester.pump(const Duration(seconds: 21));
    expect(room.failure(LinkRole.monitor), CodeProblem.timeout);
    room.retry(LinkRole.monitor);
    await tester.pump();
    expect(room.code, code);
    expect(peers.first.calls, contains('close'));
    await offer(LinkRole.monitor, 'm2');
    await tester.pump();
    peers.last.linkUp();
    await tester.pump();
    expect(joined.keys, [LinkRole.monitor]);
  });

  test('No internet leaves no active room or direct transports', () async {
    hub.reachable = false;
    await room.open(roles);
    expect(room.problem, CodeProblem.noInternet);
    expect(room.closed, isTrue);
    expect(peers, isEmpty);
  });
}
