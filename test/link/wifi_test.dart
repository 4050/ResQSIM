import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim/link/wifi.dart';
import 'package:resqsim/platform/wifi_io.dart';
import 'package:resqsim/ui/patient_controller.dart';

import 'wifi_fakes.dart';

Future<void> _flush() => Future<void>.delayed(Duration.zero);

/// Waits for real sockets, polling [done].
Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue);
}

void main() {
  group('Endpoint.parse', () {
    test('address with and without port', () {
      expect(Endpoint.parse(' 192.168.1.20 '), const Endpoint('192.168.1.20'));
      expect(Endpoint.parse('192.168.1.20:5000'), const Endpoint('192.168.1.20', port: 5000));
      expect(const Endpoint('10.0.0.2').address, '10.0.0.2');
      expect(const Endpoint('10.0.0.2', port: 5000).address, '10.0.0.2:5000');
    });

    test('rubbish is refused', () {
      for (final bad in ['', '   ', '1.2.3.4:', '1.2.3.4:x', ':80', '1.2.3.4:70000', 'a b']) {
        expect(Endpoint.parse(bad), isNull, reason: bad);
      }
    });
  });

  group('ReconnectingTransport', () {
    const retry = Duration(milliseconds: 20);

    test('retries until the tablet is reachable, then passes messages both ways', () async {
      final net = FakeWifiNet()..reachable = false;
      final t = ReconnectingTransport(net, const Endpoint('10.0.0.2'), retryDelay: retry);
      final got = <String>[];
      t.messages.listen(got.add);
      await _flush();
      expect(t.isConnected, isFalse);
      await _until(() => t.attempts >= 2);
      expect(t.isConnected, isFalse);

      net.reachable = true;
      await _until(() => t.isConnected);

      final server = net.serverEnds.single.$2;
      final atServer = <String>[];
      server.messages.listen(atServer.add);
      t.send('hello');
      server.send('state');
      await _flush();
      expect(atServer, ['hello']);
      expect(got, ['state']);
      await t.close();
    });

    test('reconnects by itself after the link drops', () async {
      final net = FakeWifiNet();
      final t = ReconnectingTransport(net, const Endpoint('10.0.0.2'), retryDelay: retry);
      final states = <bool>[];
      t.connection.listen(states.add);
      await _until(() => t.isConnected);

      net.serverEnds.single.$2.setLinkUp(false);
      await _flush();
      expect(t.isConnected, isFalse);

      await _until(() => t.isConnected);
      expect(net.serverEnds, hasLength(2));
      expect(states, [true, false, true]);
      await t.close();
    });

    test('closing stops retrying', () async {
      final net = FakeWifiNet()..reachable = false;
      final t = ReconnectingTransport(net, const Endpoint('10.0.0.2'), retryDelay: retry);
      await _flush();
      await t.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(t.attempts, 1);
    });
  });

  group('InstructorHub', () {
    test('every device that connects gets the state; dropped ones are removed', () async {
      final server = FakeServer();
      final controller = PatientController();
      final hub = InstructorHub(controller, server, heartbeat: const Duration(hours: 1));

      final (a, monitorEnd) = LoopbackTransport.pair();
      final remote = RemotePatient(monitorEnd);
      server.accept(a);
      await _flush();
      await _flush();
      expect(hub.links, hasLength(1));
      expect(hub.monitorConnected, isTrue);
      expect(remote.hasState, isTrue);

      controller.applyTargets({Vital.heartRate: 130}, Duration.zero);
      await _flush();
      expect(remote.vitals[Vital.heartRate], 130);

      a.setLinkUp(false);
      await _flush();
      expect(hub.links, isEmpty);
      expect(hub.monitorConnected, isFalse);

      remote.dispose();
      hub.dispose();
      controller.dispose();
      expect(server.closed, isTrue);
    });
  });

  group('IoWifiNet over real sockets', () {
    test('monitor connects to the instructor server and follows its state', () async {
      final net = IoWifiNet();
      final server = await net.serve(port: 0);
      final controller = PatientController();
      final hub = InstructorHub(controller, server, heartbeat: const Duration(milliseconds: 100));

      final transport = await net.connect(Endpoint('127.0.0.1', port: server.port));
      final remote = RemotePatient(transport);
      await _until(() => hub.monitorConnected && remote.hasState);

      controller.applyTargets({Vital.spo2: 84}, Duration.zero);
      await _until(() => remote.vitals[Vital.spo2] == 84);

      await transport.close();
      await _until(() => hub.links.isEmpty);

      remote.dispose();
      hub.dispose();
      controller.dispose();
    });

    test('unreachable tablet throws', () async {
      final net = IoWifiNet();
      final server = await net.serve(port: 0);
      final port = server.port;
      await server.close();
      await expectLater(
        net.connect(Endpoint('127.0.0.1', port: port), timeout: const Duration(seconds: 2)),
        throwsA(anything),
      );
    });

    test('lists local addresses without loopback', () async {
      final list = await IoWifiNet().localAddresses();
      expect(list, isNot(contains('127.0.0.1')));
    });

    test('hello from a device is a valid protocol message', () {
      // Guards the role names the server relies on.
      expect(LinkMessage.decode(const HelloMessage(role: LinkRole.monitor).encode()), isA<HelloMessage>());
    });
  });

  group('FoundTablets', () {
    test('resolved tablets are listed, IPv4 preferred, lost ones removed', () {
      final t = FoundTablets();
      expect(t.resolved('Room 2', const [], linkPort), isFalse);
      expect(t.resolved('Room 2', const ['fe80::1', '192.168.1.30'], linkPort), isTrue);
      expect(t.resolved('Room 1', const ['192.168.1.20'], linkPort), isTrue);
      expect(t.resolved('Room 1', const ['192.168.1.20'], linkPort), isFalse);
      expect(t.list.map((e) => e.name), ['Room 1', 'Room 2']);
      expect(t.list.last.host, '192.168.1.30');
      expect(t.lost('Room 1'), isTrue);
      expect(t.lost('Room 1'), isFalse);
      expect(t.list.single.name, 'Room 2');
    });
  });
}
