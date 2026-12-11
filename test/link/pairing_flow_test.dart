import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/pairing_flow.dart';
import 'package:resqsim/link/signal_codec.dart';

import 'fakes.dart';

void main() {
  late FakeConnector connector;
  late FakeCamera camera;
  String? seen;

  setUp(() {
    final (a, _) = LoopbackTransport.pair();
    connector = FakeConnector(a);
    camera = FakeCamera();
    seen = null;
  });

  PairingFlow instructor() => PairingFlow.instructor(
    connector: connector,
    camera: camera,
    device: LinkRole.monitor,
    decode: (_, _, _) => seen,
    scanInterval: const Duration(hours: 1),
  );

  PairingFlow device() => PairingFlow.device(
    connector: connector,
    camera: camera,
    myRole: LinkRole.monitor,
    decode: (_, _, _) => seen,
    scanInterval: const Duration(hours: 1),
  );

  test('device: camera first, then shows its offer', () async {
    final f = device();
    await f.start();
    expect(camera.started, isTrue);
    expect(f.step, PairingStep.showingOffer);
    final offer = Signal.decode(f.code!);
    expect(offer.type, SignalType.offer);
    expect(offer.role, LinkRole.monitor);
    expect(connector.calls, ['offer:monitor']);
    f.dispose();
  });

  test('device: scans the instructor reply and connects', () async {
    final f = device();
    await f.start();
    f.scanAnswer();
    expect(f.step, PairingStep.scanning);

    await f.scanOnce(); // nothing in view yet
    expect(f.step, PairingStep.scanning);

    seen = fakeCode(SignalType.answer, LinkRole.instructor);
    await f.scanOnce();
    expect(f.step, PairingStep.connecting);
    expect(connector.calls.last, 'accept:instructor');
    expect(camera.stopped, isTrue);

    connector.linkUp();
    await Future<void>.delayed(Duration.zero);
    expect(f.step, PairingStep.connected);
    expect(f.transport.isConnected, isTrue);
    f.dispose();
  });

  test('device refuses a foreign code, an offer or a reply not from the instructor', () async {
    final f = device();
    await f.start();
    f.scanAnswer();
    for (final bad in [
      'https://example.com',
      fakeCode(SignalType.offer, LinkRole.monitor),
      fakeCode(SignalType.answer, LinkRole.ventilator),
    ]) {
      seen = bad;
      await f.scanOnce();
      expect(f.step, PairingStep.scanning, reason: bad);
      expect(f.problem, PairingProblem.wrongCode, reason: bad);
    }
    f.dispose();
  });

  test('instructor: scans the device first, shows its reply, connects', () async {
    final f = instructor();
    await f.start();
    expect(camera.started, isTrue);
    expect(f.step, PairingStep.scanning);
    expect(connector.calls, isEmpty);

    seen = fakeCode(SignalType.offer, LinkRole.monitor);
    await f.scanOnce();
    expect(f.step, PairingStep.showingAnswer);
    final reply = Signal.decode(f.code!);
    expect(reply.type, SignalType.answer);
    expect(reply.role, LinkRole.instructor);
    expect(connector.calls, ['answer:instructor']);

    connector.linkUp();
    await Future<void>.delayed(Duration.zero);
    expect(f.step, PairingStep.connected);
    f.dispose();
  });

  test('instructor connecting the monitor refuses the ventilator code', () async {
    final f = instructor();
    await f.start();
    seen = fakeCode(SignalType.offer, LinkRole.ventilator);
    await f.scanOnce();
    expect(f.step, PairingStep.scanning);
    expect(f.problem, PairingProblem.wrongCode);
    f.dispose();
  });

  test('camera refused', () async {
    camera.deny = true;
    final f = instructor();
    await f.start();
    expect(f.step, PairingStep.failed);
    expect(f.problem, PairingProblem.cameraDenied);
    f.dispose();
  });

  test('WebRTC unavailable', () async {
    connector.failOffer = true;
    final f = device();
    await f.start();
    expect(f.problem, PairingProblem.unsupported);
    f.dispose();
  });

  test('channel that never opens times out', () async {
    final f = PairingFlow.instructor(
      connector: connector,
      camera: camera,
      device: LinkRole.monitor,
      decode: (_, _, _) => seen,
      scanInterval: const Duration(hours: 1),
      connectTimeout: const Duration(milliseconds: 20),
    );
    await f.start();
    seen = fakeCode(SignalType.offer, LinkRole.monitor);
    await f.scanOnce();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(f.step, PairingStep.failed);
    expect(f.problem, PairingProblem.timeout);
    f.dispose();
  });

  test('scan timer reads frames on its own', () async {
    final f = PairingFlow.instructor(
      connector: connector,
      camera: camera,
      device: LinkRole.monitor,
      decode: (_, _, _) => seen,
      scanInterval: const Duration(milliseconds: 5),
    );
    seen = fakeCode(SignalType.offer, LinkRole.monitor);
    await f.start();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(f.step, PairingStep.showingAnswer);
    f.dispose();
  });
}
