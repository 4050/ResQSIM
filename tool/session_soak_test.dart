// Run separately with flutter test tool/session_soak_test.dart -r expanded.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/state/monitor_feed.dart';
import 'package:resqsim/state/patient_controller.dart';
import 'package:resqsim/state/ventilator_controller.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

void main() {
  test('four simulated hours of monitor and ventilation with fixed waveform storage', () {
    final monitor = MonitorFeed();
    final patient = PatientController();
    final vent = VentilatorController();
    addTearDown(monitor.dispose);
    addTearDown(patient.dispose);
    addTearDown(vent.dispose);
    final channels = [monitor.ecg, monitor.pleth, monitor.co2, vent.pressure, vent.flow, vent.volume];
    final storage = channels.map((c) => c.values).toList();
    const step = Duration(milliseconds: 20);
    for (var minute = 0; minute < 240; minute++) {
      patient.applyTargets({Vital.heartRate: minute.isEven ? 100 : 75}, const Duration(seconds: 20));
      vent.setManualAlarms(minute.isEven ? {VentAlarm.lowVolume} : {});
      for (var i = 0; i < 3000; i++) {
        patient.advance(step);
        monitor.generate(step, patient.vitals);
        vent.advance(step);
      }
      for (final (index, channel) in channels.indexed) {
        expect(channel.values, same(storage[index]));
      }
      expect(vent.alarms.history.length, lessThanOrEqualTo(100));
      expect(vent.lastLoop.length, inInclusiveRange(1, vent.sampleRate * 16));
      if ((minute + 1) % 30 == 0) {
        debugPrint('minute=${minute + 1} process_rss_mib=${(ProcessInfo.currentRss / 1048576).toStringAsFixed(1)}');
      }
    }
    expect(patient.elapsed, const Duration(hours: 4));
    expect(vent.elapsed, patient.elapsed);
    expect(monitor.ecg.sweep, 2400);
    expect(vent.pressure.sweep, 1800);
    expect(patient.patient.log.length, 240);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
