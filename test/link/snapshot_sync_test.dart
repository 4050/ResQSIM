import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/engine/vent_alarms.dart';
import 'package:resqsim/engine/ventilator.dart';
import 'package:resqsim/link/instructor_link.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim/link/remote_ventilator.dart';
import 'package:resqsim/link/ventilator_link.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/state/ventilator_controller.dart';
import 'package:resqsim_network/resqsim_network.dart';

void main() {
  const second = Duration(seconds: 1);
  testWidgets('reconnect applies current values and instructor time without replaying missed breaths', (tester) async {
    final owner = PatientController();
    final vent = VentilatorController();
    final (a, b) = LoopbackTransport.pair();
    final (c, d) = LoopbackTransport.pair();
    final monitor = InstructorLink(owner, a);
    final lung = VentilatorLink(owner, c);
    final screen = RemotePatient(b);
    final machine = RemoteVentilator(vent, d);
    addTearDown(owner.dispose);
    addTearDown(vent.dispose);
    addTearDown(monitor.dispose);
    addTearDown(lung.dispose);
    addTearDown(screen.dispose);
    addTearDown(machine.dispose);
    await tester.pump();
    owner.applyTargets({Vital.heartRate: 120}, Duration.zero);
    owner.applyTargets({Vital.heartRate: 60}, second * 30);
    owner.advance(second * 10);
    vent.advance(second * 2);
    vent.editSetting(VentSetting.peep, 1);
    final draft = vent.draft;
    final local = vent.elapsed;
    await tester.pump();
    expect(screen.vitals[Vital.heartRate], 100);
    a.setLinkUp(false);
    c.setLinkUp(false);
    await tester.pump();
    owner.advance(second * 10);
    owner.toggleFault(SignalFault.plethOff);
    lung.setLung(LungParam.compliance, 25);
    lung.toggleAlarm(VentAlarm.lowVolume);
    owner.togglePause();
    owner.advance(second * 15);
    final (e, f) = LoopbackTransport.pair();
    final (g, h) = LoopbackTransport.pair();
    monitor.attach(e);
    screen.attach(f);
    lung.attach(g);
    machine.attach(h);
    await tester.pump();
    expect(screen.elapsed, second * 20);
    expect(machine.sessionElapsed, screen.elapsed);
    expect(screen.appliedRevision, owner.revision);
    expect(machine.appliedRevision, owner.revision);
    expect(screen.vitals[Vital.heartRate], 80);
    expect(screen.faults, contains(SignalFault.plethOff));
    expect(screen.paused && vent.paused, isTrue);
    expect(vent.lung.compliance, 25);
    expect(vent.alarms.manual, contains(VentAlarm.lowVolume));
    expect(vent.elapsed, local);
    expect(vent.draft, draft);

    // A higher transport sequence must not override a newer manual action.
    e.send(
      StateMessage(
        station: owner.stationId,
        seq: 999,
        revision: owner.revision - 1,
        elapsed: owner.elapsed,
        vitals: VitalSigns.initial(),
        paused: false,
      ).encode(),
    );
    g.send(
      LungMessage(
        station: owner.stationId,
        seq: 999,
        revision: owner.revision - 1,
        elapsed: owner.elapsed,
        lung: Lung.initial(),
        paused: false,
        session: 0,
      ).encode(),
    );
    await tester.pump();
    expect(screen.paused && vent.paused, isTrue);
    expect(vent.lung.compliance, 25);
    owner.togglePause();
    owner.advance(second * 10);
    await tester.pump(second);
    expect(screen.vitals[Vital.heartRate], 60);
    expect(machine.sessionElapsed, second * 30);
    expect(vent.draft, draft);
    owner.reset();
    await tester.pump();
    expect(screen.elapsed, Duration.zero);
    expect(machine.sessionElapsed, Duration.zero);
    expect(machine.appliedRevision, owner.revision);
    expect(vent.alarms.manual, isEmpty);
  });
}
