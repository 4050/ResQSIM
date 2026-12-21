import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/features/pairing/device_pairing_view_model.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../../link/fakes.dart';

void main() {
  for (final role in [LinkRole.monitor, LinkRole.ventilator]) {
    test('${role.name} retries without reusing an invitation and rejects stale channels', () {
      final hub = FakeRelayHub();
      final engine = NetworkEngine<RemotePatient>(
        role: role,
        createEndpoint: (_, channel) => RemotePatient(channel),
        factories: LinkFactories(connector: () => FakeConnector(LoopbackTransport.pair().$1), relay: hub.channel),
      );
      final model = DevicePairingViewModel(engine, native: false, invitation: '123456');
      addTearDown(model.dispose);
      expect(model.initialCode, '123456');
      final first = model.complete;
      model.retry();
      expect(model.initialCode, isNull);
      final stale = LoopbackTransport.pair().$1;
      first(stale);
      expect(stale.isConnected, isFalse);
      final pending = model.complete;
      model.cancel();
      final lateChannel = LoopbackTransport.pair().$1;
      pending(lateChannel);
      expect(lateChannel.isConnected, isFalse);
      expect(model.remote, isNull);
      expect(model.pairing, isNull);
    });
  }
}
