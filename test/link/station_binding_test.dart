import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/link/instructor_link.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim/link/remote_ventilator.dart';
import 'package:resqsim/link/ventilator_link.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/state/ventilator_controller.dart';
import 'package:resqsim_network/resqsim_network.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

void main() {
  testWidgets('new transports restart packet numbers but cannot roll back a bound station', (tester) async {
    final owner = PatientController();
    final (a, b) = LoopbackTransport.pair();
    final (c, d) = LoopbackTransport.pair();
    final screen = RemotePatient(b);
    final vent = VentilatorController();
    final machine = RemoteVentilator(vent, d);
    addTearDown(owner.dispose);
    addTearDown(screen.dispose);
    addTearDown(vent.dispose);
    addTearDown(machine.dispose);
    String state(int seq, int time) => StateMessage(
      station: owner.stationId,
      session: 1,
      seq: seq,
      elapsed: Duration(seconds: time),
      paused: false,
      vitals: VitalSigns.initial(),
    ).encode();
    String lung(int seq, int session, double resistance) => LungMessage(
      station: owner.stationId,
      session: session,
      seq: seq,
      lung: Lung.initial().withValue(LungParam.resistance, resistance),
      paused: false,
    ).encode();
    a.send(state(20, 15));
    c.send(lung(20, 1, 30));
    await tester.pump();
    final (nextA, nextB) = LoopbackTransport.pair();
    final (nextC, nextD) = LoopbackTransport.pair();
    screen.attach(nextB);
    machine.attach(nextD);
    nextA.send(state(25, 5));
    nextC.send(lung(25, 0, 10));
    await tester.pump();
    expect(screen.elapsed.inSeconds, 15);
    expect(vent.lung.resistance, 30);
    nextA.send(state(0, 17));
    nextC.send(lung(0, 1, 35));
    await tester.pump();
    expect(screen.elapsed.inSeconds, 17);
    expect(vent.lung.resistance, 35);
  });

  testWidgets('monitor rejects a different instructor on reconnect until explicitly unpaired', (tester) async {
    final a = PatientController();
    final b = PatientController();
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    a.applyTargets({Vital.heartRate: 115}, Duration.zero);
    b.applyTargets({Vital.heartRate: 45}, Duration.zero);
    final (first, display) = LoopbackTransport.pair();
    final host = InstructorLink(a, first);
    addTearDown(host.dispose);
    final screen = RemotePatient(display);
    await tester.pump();
    expect(screen.vitals[Vital.heartRate], 115);
    first.setLinkUp(false);
    final (other, crossed) = LoopbackTransport.pair();
    final wrong = InstructorLink(b, other);
    addTearDown(wrong.dispose);
    screen.attach(crossed);
    await tester.pump();
    expect(screen.vitals[Vital.heartRate], 115);
    expect(screen.isConnected, isFalse);
    expect(wrong.delivery.confirmed, isNull);

    final (back, same) = LoopbackTransport.pair();
    host.attach(back);
    screen.attach(same);
    a.reset();
    a.applyTargets({Vital.heartRate: 95}, Duration.zero);
    await tester.pump();
    expect(screen.vitals[Vital.heartRate], 95);
    screen.dispose();

    final (fresh, paired) = LoopbackTransport.pair();
    wrong.attach(fresh);
    final replacement = RemotePatient(paired);
    addTearDown(replacement.dispose);
    await tester.pump();
    expect(replacement.vitals[Vital.heartRate], 45);
  });

  testWidgets('crossed ventilator link neither changes the lung nor reports trainee settings', (tester) async {
    final a = PatientController();
    final b = PatientController();
    final vent = VentilatorController();
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    addTearDown(vent.dispose);
    final (first, display) = LoopbackTransport.pair();
    final host = VentilatorLink(a, first);
    final machine = RemoteVentilator(vent, display);
    addTearDown(host.dispose);
    addTearDown(machine.dispose);
    host.setLung(LungParam.compliance, 25);
    await tester.pump();
    vent.editMode(VentMode.pcCmv);
    vent.confirm();
    first.setLinkUp(false);
    final (other, crossed) = LoopbackTransport.pair();
    final wrong = VentilatorLink(b, other);
    addTearDown(wrong.dispose);
    wrong.setLung(LungParam.compliance, 70);
    machine.attach(crossed);
    await tester.pump();
    expect(vent.lung.compliance, 25);
    expect(vent.active.mode, VentMode.pcCmv);
    expect(machine.isConnected, isFalse);
    expect(wrong.status, isNull);
    expect(wrong.delivery.confirmed, isNull);

    final restored = PatientController.fromSnapshot(a.snapshot());
    addTearDown(restored.dispose);
    final (back, same) = LoopbackTransport.pair();
    final resumed = VentilatorLink(restored, back);
    addTearDown(resumed.dispose);
    machine.attach(same);
    resumed.setLung(LungParam.compliance, 35);
    await tester.pump();
    expect(vent.lung.compliance, 35);
    expect(resumed.status?.settings.mode, VentMode.pcCmv);
  });
}
