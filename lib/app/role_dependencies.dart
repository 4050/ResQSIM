import 'package:resqsim_network/resqsim_network.dart';

import '../features/pairing/device_pairing_view_model.dart';
import '../link/device_link.dart';
import '../link/display_endpoint.dart';
import '../link/instructor_link.dart';
import '../link/remote_patient.dart';
import '../link/remote_ventilator.dart';
import '../link/ventilator_link.dart';
import '../state/patient_controller.dart';
import '../state/ventilator_controller.dart';

/// App-level configuration. Each role owns and disposes its own session.
class RoleDependencies {
  RoleDependencies({required this.link, required this.native, Duration Function()? clock})
    : now = clock ?? _elapsedClock();

  final LinkFactories link;
  final bool native;
  final Duration Function() now;

  static Duration Function() _elapsedClock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }

  NetworkEngine<DeviceLink> instructor(PatientController controller) => NetworkEngine<DeviceLink>(
    role: LinkRole.instructor,
    factories: link,
    createEndpoint: (role, transport) => switch (role) {
      LinkRole.monitor => InstructorLink(controller, transport),
      LinkRole.ventilator => VentilatorLink(controller, transport),
      LinkRole.instructor => throw ArgumentError.value(role, 'role'),
    },
  )..start(native: native);

  DevicePairingViewModel<RemotePatient> monitor(String? invitation) =>
      _display(LinkRole.monitor, invitation, RemotePatient.new);

  DevicePairingViewModel<RemoteVentilator> ventilator(VentilatorController controller, String? invitation) =>
      _display(LinkRole.ventilator, invitation, (channel) => RemoteVentilator(controller, channel));

  DevicePairingViewModel<T> _display<T extends DisplayEndpoint>(
    LinkRole role,
    String? invitation,
    T Function(LinkTransport) create,
  ) => DevicePairingViewModel(
    NetworkEngine<T>(role: role, factories: link, createEndpoint: (_, channel) => create(channel)),
    native: native,
    invitation: invitation,
  );
}
