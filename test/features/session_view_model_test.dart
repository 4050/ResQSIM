import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/app/role_dependencies.dart';
import 'package:resqsim/features/instructor/instructor_session_view_model.dart';
import 'package:resqsim/features/pairing/device_pairing_view_model.dart';
import 'package:resqsim/link/display_endpoint.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim_network/resqsim_network.dart';

class _Display implements DisplayEndpoint {
  _Display(this.transport);
  @override
  LinkTransport transport;
  @override
  bool isConnected = true;
  @override
  bool versionMismatch = false;
  @override
  void attach(LinkTransport transport) => this.transport = transport;
  @override
  void dispose() {}
}

void main() {
  const role = LinkRole.monitor;
  test('a cancelled QR flow rejects late transports and leaves both slots free', () {
    final patient = PatientController();
    addTearDown(patient.dispose);
    final dependencies = RoleDependencies(link: const LinkFactories(stationOnLaunch: false), native: false);
    final model = InstructorSessionViewModel(dependencies.instructor(patient));
    addTearDown(model.dispose);
    final (channel, peer) = LoopbackTransport.pair();
    addTearDown(peer.close);
    model.beginDirect(role);
    expect(model.directRole, role);
    final lateResponse = model.connectDirect;
    model.cancelDirect();
    expect(model.directRole, isNull);
    model.beginDirect(LinkRole.ventilator);
    lateResponse(channel);
    expect(channel.isConnected, isFalse);
    expect(model.links, isEmpty);
    expect(model.directRole, LinkRole.ventilator);
  });

  test('display prioritizes version mismatch and only offers recovery with a keeper', () {
    final engine = NetworkEngine<_Display>(role: role, createEndpoint: (_, channel) => _Display(channel));
    final model = DevicePairingViewModel(engine, native: false);
    addTearDown(model.dispose);
    final (channel, peer) = LoopbackTransport.pair();
    addTearDown(peer.close);
    engine.connect(role, channel);
    expect(model.status, DeviceStatus.connected);
    model.remote!.versionMismatch = true;
    expect(model.status, DeviceStatus.mismatch);
    model.remote!
      ..versionMismatch = false
      ..isConnected = false;
    expect(model.status, DeviceStatus.lost);
    expect(model.showRecovery, isFalse);
  });
}
