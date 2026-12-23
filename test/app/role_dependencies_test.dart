import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/app/role_dependencies.dart';
import 'package:resqsim/engine/vent_alarms.dart';
import 'package:resqsim/engine/ventilator.dart';
import 'package:resqsim/link/instructor_link.dart';
import 'package:resqsim/link/remote_ventilator.dart';
import 'package:resqsim/link/ventilator_link.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/state/ventilator_controller.dart';
import 'package:resqsim_network/resqsim_network.dart';

void main() {
  test('each instructor session owns its links and routes devices by role', () {
    final dependencies = RoleDependencies(link: const LinkFactories(), native: false);
    final patient = PatientController();
    addTearDown(patient.dispose);
    final first = dependencies.instructor(patient);
    final second = dependencies.instructor(patient);
    addTearDown(second.dispose);
    final monitor = LoopbackTransport.pair().$1;
    final ventilator = LoopbackTransport.pair().$1;
    first.connect(LinkRole.monitor, monitor);
    first.connect(LinkRole.ventilator, ventilator);
    expect(first.links[LinkRole.monitor], isA<InstructorLink>());
    expect(first.links[LinkRole.ventilator], isA<VentilatorLink>());
    expect(second.links, isEmpty);
    first.dispose();
    expect(monitor.isConnected, isFalse);
    expect(ventilator.isConnected, isFalse);
  });

  test('pairing the ventilator again keeps the lung on both sides', () async {
    final dependencies = RoleDependencies(link: const LinkFactories(stationOnLaunch: false), native: false);
    final patient = PatientController();
    final controller = VentilatorController();
    final host = dependencies.instructor(patient);
    final device = NetworkEngine<RemoteVentilator>(
      role: LinkRole.ventilator,
      createEndpoint: (_, channel) => RemoteVentilator(controller, channel),
    );
    addTearDown(patient.dispose);
    addTearDown(controller.dispose);
    addTearDown(host.dispose);
    addTearDown(device.dispose);

    LoopbackTransport pair() {
      final (a, b) = LoopbackTransport.pair();
      host.connect(LinkRole.ventilator, a);
      device.connect(LinkRole.ventilator, b);
      return a;
    }

    final first = pair();
    final link = host.links[LinkRole.ventilator]! as VentilatorLink;
    link.setLung(LungParam.compliance, 20);
    link.toggleAlarm(VentAlarm.highPressure);
    await pumpEventQueue();
    expect(controller.lung.compliance, 20);

    first.setLinkUp(false);
    await pumpEventQueue();
    pair();
    await pumpEventQueue();
    expect(host.links[LinkRole.ventilator], same(link));
    expect(link.deviceConnected, isTrue);
    expect(link.lung.compliance, 20);
    expect(controller.lung.compliance, 20);
    expect(controller.alarms.manual, {VentAlarm.highPressure});

    patient.reset();
    await pumpEventQueue();
    expect(controller.lung, Lung.initial());
  });

  test('display sessions use the supplied clock and keep invitations separate', () {
    var elapsed = Duration.zero;
    final dependencies = RoleDependencies(
      link: LinkFactories(stationOnLaunch: false, connector: () => null),
      native: false,
      clock: () => elapsed,
    );
    final controller = VentilatorController();
    addTearDown(controller.dispose);
    final monitor = dependencies.monitor('123456');
    final ventilator = dependencies.ventilator(controller, null);
    addTearDown(monitor.dispose);
    addTearDown(ventilator.dispose);
    expect(monitor.initialCode, '123456');
    expect(monitor.unsupported, isTrue);
    expect(ventilator.initialCode, isNull);
    expect(ventilator.unsupported, isFalse);
    elapsed = const Duration(milliseconds: 200);
    expect(dependencies.now(), elapsed);
  });
}
