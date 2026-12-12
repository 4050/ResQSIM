import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/code_pairing.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/signal_codec.dart';

import 'package:resqsim/link/qr_payload.dart';

import 'fakes.dart';

Future<void> _flush() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeRelayHub hub;
  late FakeConnector instructorConn;
  late FakeConnector deviceConn;

  setUp(() {
    hub = FakeRelayHub();
    final (a, b) = LoopbackTransport.pair();
    instructorConn = FakeConnector(a);
    deviceConn = FakeConnector(b);
  });

  CodePairing instructor({Random? random, LinkRole device = LinkRole.monitor, Duration? connectTimeout}) =>
      CodePairing.instructor(
        connector: instructorConn,
        relay: hub.channel(),
        device: device,
        random: random,
        connectTimeout: connectTimeout ?? const Duration(seconds: 20),
      );

  CodePairing device({LinkRole role = LinkRole.monitor, Duration? answerTimeout}) => CodePairing.device(
    connector: deviceConn,
    relay: hub.channel(),
    myRole: role,
    answerTimeout: answerTimeout ?? const Duration(seconds: 15),
    retryDelay: const Duration(milliseconds: 10),
  );

  test('device QR rejects room invites, short codes and instructor roles', () {
    expect(readDeviceInvitation(deviceInvitation(LinkRole.monitor, '001234')), (LinkRole.monitor, '001234'));
    for (final raw in [
      'RQS-DEVICE1:instructor:123456',
      'RQS-DEVICE1:monitor:12345',
      'https://example.org/#room=123456',
    ]) {
      expect(readDeviceInvitation(raw), isNull);
    }
  });

  test('instructor pairs both stations in sequence without replacing the first', () async {
    final vacant = {LinkRole.monitor, LinkRole.ventilator};
    final active = <CodePairing>[];
    for (final role in [...vacant]) {
      final (a, b) = LoopbackTransport.pair();
      final local = FakeConnector(a);
      final station = CodePairing.instructor(
        connector: FakeConnector(b),
        relay: hub.channel(),
        device: role,
        reverse: true,
      );
      final scanner = CodePairing.device(
        connector: local,
        relay: hub.channel(),
        myRole: LinkRole.instructor,
        reverse: true,
        allowedDevices: vacant,
      );
      await station.start();
      await scanner.start();
      if (role == LinkRole.monitor) scanner.scannedRole = role;
      await scanner.submit(station.code!);
      await _flush();
      expect(scanner.matchedRole, role);
      expect(local.calls, ['offer:instructor', 'accept:${role.name}']);
      local.linkUp();
      await _flush();
      vacant.remove(role);
      active.addAll([scanner, station]);
      for (final pairing in active) {
        expect(pairing.step, CodeStep.connected);
        expect(pairing.transport.isConnected, isTrue);
      }
    }
    for (final pairing in active) {
      pairing.dispose();
    }
  });

  test('codes: six digits, spaces ignored', () {
    expect(CodePairing.normalize(' 482 913 '), '482913');
    for (final bad in ['', '12345', '1234567', '12a456', '12-456']) {
      expect(CodePairing.normalize(bad), isNull, reason: bad);
    }
  });

  test('instructor shows a six-digit code registered on the relay', () async {
    final i = instructor();
    await i.start();
    expect(i.step, CodeStep.showingCode);
    expect(CodePairing.normalize(i.code!), i.code);
    expect((i.relay as FakeRelay).id, instructorRelayId(i.code!));
    i.dispose();
  });

  test('device types the code, both sides connect, the relay is closed', () async {
    final i = instructor();
    await i.start();
    final d = device();
    await d.start();
    expect(d.step, CodeStep.enteringCode);

    expect(await d.submit(i.code!), isTrue);
    await _flush();
    expect(deviceConn.calls, ['offer:monitor', 'accept:instructor']);
    expect(instructorConn.calls, ['answer:instructor']);
    expect(i.step, CodeStep.connecting);
    expect(d.step, CodeStep.connecting);

    instructorConn.linkUp();
    await _flush();
    expect(i.step, CodeStep.connected);
    expect(d.step, CodeStep.connected);
    expect((i.relay as FakeRelay).closed, isTrue);
    expect((d.relay as FakeRelay).closed, isTrue);
    expect(i.transport.isConnected, isTrue);
    i.dispose();
    d.dispose();
  });

  test('a code nobody shows is retried, then fails as not found', () async {
    final d = device(answerTimeout: const Duration(milliseconds: 80));
    await d.start();
    await d.submit('000000');
    await _flush();
    expect(d.step, CodeStep.connecting, reason: 'keeps trying while the instructor may be reconnecting');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(d.step, CodeStep.failed);
    expect(d.problem, CodeProblem.codeNotFound);
    final offers = (d.relay as FakeRelay).sent.where((m) => m.$2 == 'OFFER').length;
    expect(offers, greaterThan(1));
    expect(d.detail, contains('no instructor online'));
    d.dispose();
  });

  test('the request is resent until the instructor is back on the relay', () async {
    final i = CodePairing.instructor(
      connector: instructorConn,
      relay: hub.channel(),
      device: LinkRole.monitor,
      retryDelay: const Duration(milliseconds: 10),
    );
    await i.start();
    final code = i.code!;
    (i.relay as FakeRelay).drop();
    await _flush();
    expect(i.reconnecting, isTrue);

    final d = device();
    await d.start();
    await d.submit(code);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(i.reconnecting, isFalse);
    expect(i.code, code, reason: 'the same code works after reconnecting');
    expect((i.relay as FakeRelay).id, instructorRelayId(code));
    expect(instructorConn.calls, ['answer:instructor']);
    expect(deviceConn.calls, ['offer:monitor', 'accept:instructor']);
    instructorConn.linkUp();
    await _flush();
    expect(i.step, CodeStep.connected);
    expect(d.step, CodeStep.connected);
    i.dispose();
    d.dispose();
  });

  test('no answer in time fails as not found', () async {
    // The instructor exists but is busy with another device role.
    final i = instructor(device: LinkRole.ventilator);
    await i.start();
    final d = device(answerTimeout: const Duration(milliseconds: 30));
    await d.start();
    await d.submit(i.code!);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(instructorConn.calls, isEmpty, reason: 'offer from the wrong device role is ignored');
    expect(i.step, CodeStep.showingCode);
    expect(d.problem, CodeProblem.codeNotFound);
    expect(d.detail, contains('did not answer'));
    i.dispose();
    d.dispose();
  });

  test('the log shows each step on both sides', () async {
    final i = instructor();
    await i.start();
    final d = device();
    await d.start();
    await d.submit(i.code!);
    await _flush();
    instructorConn.log?.call('ice checking');
    instructorConn.linkUp();
    await _flush();
    final il = i.log.join('\n');
    final dl = d.log.join('\n');
    expect(i.log.first, endsWith('I app build dev'), reason: 'the build is named first');
    expect(il, contains('relay: online, waiting for a monitor'));
    expect(il, contains('relay: got OFFER from resqsim-v1-device-'));
    expect(il, contains('relay: ANSWER -> resqsim-v1-device-'));
    expect(il, contains('webrtc: ice checking'), reason: 'connector events reach the log');
    expect(il, contains('direct channel open'));
    expect(dl, contains('relay: OFFER -> ${instructorRelayId(i.code!)}'));
    expect(dl, contains('relay: got ANSWER'));
    expect(dl, contains('candidates '));
    i.dispose();
    d.dispose();
  });

  test('the log says why an offer was ignored and is capped', () async {
    final i = instructor(device: LinkRole.ventilator);
    await i.start();
    final d = device(answerTimeout: const Duration(milliseconds: 30));
    await d.start();
    await d.submit(i.code!);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(i.log.join('\n'), contains('ignored: monitor offer, waiting for a ventilator'));
    expect(d.log.join('\n'), contains('no ANSWER in 0 s'));
    expect(d.log.length, lessThanOrEqualTo(CodePairing.maxLogLines));
    i.dispose();
    d.dispose();
  });

  test('an instructor reconnecting reuses its code', () async {
    final i = CodePairing.instructor(
      connector: instructorConn,
      relay: hub.channel(),
      device: LinkRole.monitor,
      fixedCode: '482913',
    );
    await i.start();
    expect(i.step, CodeStep.showingCode);
    expect(i.code, '482913');
    expect((i.relay as FakeRelay).id, instructorRelayId('482913'));
    i.dispose();
  });

  test('a reused code that is still taken fails instead of picking another', () async {
    await hub.channel().open(instructorRelayId('482913'));
    final i = CodePairing.instructor(
      connector: instructorConn,
      relay: hub.channel(),
      device: LinkRole.monitor,
      fixedCode: '482913',
    );
    await i.start();
    expect(i.step, CodeStep.failed);
    expect(i.detail, contains('still registered'));
    i.dispose();
  });

  test('text that is not a code is refused and nothing is sent', () async {
    final d = device();
    await d.start();
    expect(await d.submit('12a'), isFalse);
    expect(d.step, CodeStep.enteringCode);
    expect(deviceConn.calls, isEmpty);
    d.dispose();
  });

  test('no internet', () async {
    hub.reachable = false;
    final i = instructor();
    await i.start();
    expect(i.problem, CodeProblem.noInternet);
    expect(i.detail, contains('no internet'));
    final d = device();
    await d.start();
    await d.submit('123456');
    expect(d.problem, CodeProblem.noInternet);
    i.dispose();
    d.dispose();
  });

  test('a code already in use is replaced by a new one', () async {
    final first = instructor(random: Random(7));
    await first.start();
    final second = CodePairing.instructor(
      connector: FakeConnector(LoopbackTransport.pair().$1),
      relay: hub.channel(),
      device: LinkRole.monitor,
      random: Random(7),
    );
    await second.start();
    expect(second.step, CodeStep.showingCode);
    expect(second.code, isNot(first.code));
    first.dispose();
    second.dispose();
  });

  test('direct channel that never opens times out', () async {
    final i = instructor(connectTimeout: const Duration(milliseconds: 30));
    await i.start();
    final d = device();
    await d.start();
    await d.submit(i.code!);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(i.problem, CodeProblem.timeout);
    i.dispose();
    d.dispose();
  });

  test('WebRTC missing on the device', () async {
    deviceConn.failOffer = true;
    final i = instructor();
    await i.start();
    final d = device();
    await d.start();
    await d.submit(i.code!);
    expect(d.problem, CodeProblem.unsupported);
    expect(d.detail, contains('no WebRTC'));
    i.dispose();
    d.dispose();
  });

  test('garbage on the relay is ignored', () async {
    final i = instructor();
    await i.start();
    final stranger = hub.channel();
    await stranger.open('someone');
    stranger.send(instructorRelayId(i.code!), 'OFFER', 'hello');
    stranger.send(instructorRelayId(i.code!), 'OFFER', fakeCode(SignalType.answer, LinkRole.monitor));
    await _flush();
    expect(i.step, CodeStep.showingCode);
    expect(instructorConn.calls, isEmpty);
    i.dispose();
  });
}
