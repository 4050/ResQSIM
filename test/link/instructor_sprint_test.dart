import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/link/instructor_link.dart';
import 'package:resqsim/link/remote_patient.dart';
import 'package:resqsim/link/remote_ventilator.dart';
import 'package:resqsim/link/ventilator_link.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/state/ventilator_controller.dart';
import 'package:resqsim_network/resqsim_network.dart';

void main() {
  test('Undo restores an interrupted transition without rewinding time or erasing notes', () {
    final c = PatientController();
    c.applyTargets({Vital.heartRate: 135}, const Duration(seconds: 15));
    c.advance(const Duration(seconds: 5));
    c.applyTargets({Vital.heartRate: 40, Vital.systolic: 80, Vital.diastolic: 45}, Duration.zero);
    c.advance(const Duration(seconds: 5));
    c.addNote('checkpoint', c.elapsed);
    c.undoTargets('undo');
    expect(c.elapsed, const Duration(seconds: 10));
    expect(c.vitals[Vital.heartRate], 115);
    expect(c.vitals[Vital.systolic], 120);
    expect(c.vitals[Vital.diastolic], 80);
    expect(c.patient.log.entries.last.text, 'undo');
    expect(c.canUndo, isFalse);
    c.advance(const Duration(seconds: 5));
    expect(c.vitals[Vital.heartRate], 135);
    c.applyTargets({Vital.spo2: 82}, Duration.zero);
    c.reset();
    expect(c.canUndo, isFalse);
    c.dispose();
  });

  testWidgets('Three simulated tablets stay synchronized through 1000 edits and 10 monitor drops', (tester) async {
    final c = PatientController();
    final vent = VentilatorController();
    var (a, b) = LoopbackTransport.pair();
    final (x, y) = LoopbackTransport.pair();
    final monitorLink = InstructorLink(c, a);
    final monitor = RemotePatient(b);
    final ventLink = VentilatorLink(c, x);
    final station = RemoteVentilator(vent, y);
    await tester.pump();
    for (int i = 0; i < 1000; i++) {
      c.applyTargets({Vital.heartRate: 60 + i % 100.0, Vital.spo2: 90 + i % 10.0}, Duration.zero);
      if (i % 100 == 99) {
        a.setLinkUp(false);
        c.togglePause();
        await tester.pump();
        expect(vent.paused, isTrue);
        expect(ventLink.deviceConnected, isTrue);
        c.togglePause();
        (a, b) = LoopbackTransport.pair();
        monitorLink.attach(a);
        monitor.attach(b);
      }
      await tester.pump(const Duration(milliseconds: 20));
      expect(monitor.vitals, c.vitals);
      expect(vent.paused, isFalse);
    }
    c.undoTargets('undo');
    await tester.pump();
    expect(monitor.vitals[Vital.heartRate], 158);
    monitorLink.dispose();
    monitor.dispose();
    ventLink.dispose();
    station.dispose();
    vent.dispose();
    c.dispose();
  });
}
