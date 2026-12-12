import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/code_pairing.dart';
import 'package:resqsim/link/link_keeper.dart';
import 'package:resqsim/link/link_transport.dart';

import 'fakes.dart';

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

/// Each reconnection attempt gets a fresh data channel, like a new WebRTC
/// connection; the n-th instructor attempt and the n-th device attempt share
/// one.
class _Channels {
  final List<(LoopbackTransport, LoopbackTransport)> _pairs = [];
  final List<FakeConnector> instructor = [];
  final List<FakeConnector> device = [];

  (LoopbackTransport, LoopbackTransport) _pair(int i) {
    while (_pairs.length <= i) {
      _pairs.add(LoopbackTransport.pair());
    }
    return _pairs[i];
  }

  FakeConnector nextInstructor() {
    final c = FakeConnector(_pair(instructor.length).$1);
    instructor.add(c);
    return c;
  }

  FakeConnector nextDevice() {
    final c = FakeConnector(_pair(device.length).$2);
    device.add(c);
    return c;
  }
}

void main() {
  late FakeRelayHub hub;
  late _Channels channels;
  late LoopbackTransport oldInstructorEnd;
  late List<LinkTransport> instructorLinked;
  late List<LinkTransport> deviceLinked;
  late LinkKeeper instructor;
  late LinkKeeper device;

  setUp(() {
    hub = FakeRelayHub();
    channels = _Channels();
    (oldInstructorEnd, _) = LoopbackTransport.pair();
    instructorLinked = [];
    deviceLinked = [];
    instructor = LinkKeeper(
      code: '482913',
      isInstructor: true,
      newPairing: () => CodePairing.instructor(
        connector: channels.nextInstructor(),
        relay: hub.channel(),
        device: LinkRole.monitor,
        fixedCode: '482913',
      ),
      onLinked: instructorLinked.add,
    );
    device = LinkKeeper(
      code: '482913',
      isInstructor: false,
      newPairing: () => CodePairing.device(
        connector: channels.nextDevice(),
        relay: hub.channel(),
        myRole: LinkRole.monitor,
        retryDelay: const Duration(milliseconds: 5),
      ),
      onLinked: deviceLinked.add,
    );
  });

  tearDown(() {
    instructor.dispose();
    device.dispose();
  });

  test('nothing happens until the button is pressed', () async {
    oldInstructorEnd.setLinkUp(false);
    await _settle();
    expect(instructor.reconnecting, isFalse);
    expect(device.reconnecting, isFalse);
    expect(channels.instructor, isEmpty);
  });

  test('both sides press Reconnect and get a new connection with the same code', () async {
    oldInstructorEnd.setLinkUp(false);
    // The device may press first: it keeps resending until the instructor is back.
    device.reconnect();
    await _settle();
    expect(device.reconnecting, isTrue);
    instructor.reconnect();
    await _settle();
    expect(instructor.reconnecting, isTrue);
    expect(instructor.pairing!.code, '482913');
    expect(channels.instructor.single.calls, ['answer:instructor']);
    expect(channels.device.single.calls, ['offer:monitor', 'accept:instructor']);

    channels.instructor.single.linkUp();
    await _settle();
    expect(instructor.reconnecting, isFalse);
    expect(device.reconnecting, isFalse);
    expect(instructorLinked.single.isConnected, isTrue);
    expect(deviceLinked.single.isConnected, isTrue);
    expect(identical(instructorLinked.single, channels.instructor.single.transport), isTrue);
    expect(instructor.lastProblem, isNull);
  });

  test('a failed attempt is reported and can be tried again', () async {
    hub.reachable = false;
    instructor.reconnect();
    await _settle();
    expect(instructor.reconnecting, isFalse);
    expect(instructor.lastProblem, CodeProblem.noInternet);
    expect(instructor.lastDetail, contains('no internet'));

    hub.reachable = true;
    instructor.reconnect();
    await _settle();
    expect(instructor.reconnecting, isTrue);
    expect(instructor.lastProblem, isNull);
  });

  test('a second press while waiting does nothing, cancel stops waiting', () async {
    instructor.reconnect();
    await _settle();
    instructor.reconnect();
    await _settle();
    expect(channels.instructor, hasLength(1));
    instructor.cancel();
    expect(instructor.reconnecting, isFalse);
    await _settle();
    // The code is free again for the next attempt.
    instructor.reconnect();
    await _settle();
    expect(instructor.reconnecting, isTrue);
    expect(instructor.lastProblem, isNull);
  });

  test('linking unavailable is reported', () {
    final k = LinkKeeper(code: '1', isInstructor: true, newPairing: () => null, onLinked: (_) {});
    k.reconnect();
    expect(k.lastProblem, CodeProblem.unsupported);
    expect(k.reconnecting, isFalse);
    k.dispose();
  });
  testWidgets('Recover both ends without exposing the original code on the relay', (tester) async {
    final (a, b) = LoopbackTransport.pair();
    device.watch(b);
    instructor.watch(a);
    await tester.pump();
    a.setLinkUp(false);
    await tester.pump();
    expect(instructor.recovering, isTrue);
    expect(device.recovering, isTrue);
    expect((instructor.pairing!.relay as FakeRelay).id, startsWith('resqsim-rejoin-'));
    await tester.pump(const Duration(milliseconds: 20));
    expect(channels.device.single.calls, contains('accept:instructor'));
    channels.instructor.single.linkUp();
    await tester.pump();
    expect(instructorLinked.single.isConnected, isTrue);
    expect(deviceLinked.single.isConnected, isTrue);
    await instructorLinked.single.close();
    await tester.pump();
    instructor.cancel();
    device.cancel();
  });

  testWidgets('Cancel stops recovery during backoff', (tester) async {
    final (a, b) = LoopbackTransport.pair();
    device.watch(b);
    instructor.watch(a);
    await tester.pump();
    hub.reachable = false;
    a.setLinkUp(false);
    await tester.pump();
    expect(instructor.recovering, isTrue);
    instructor.cancel();
    device.cancel();
    await tester.pump(const Duration(seconds: 10));
    expect(channels.instructor, hasLength(1));
    expect(channels.device, hasLength(1));
  });
}
