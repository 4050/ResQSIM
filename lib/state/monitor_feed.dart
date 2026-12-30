import 'dart:math' as math;

import 'package:resqsim_waveforms/resqsim_waveforms.dart';

import '../engine/patient.dart';
import 'sweep_buffer.dart';

/// Waveform buffers shared by the students' monitor and the instructor's
/// mirror, so both show exactly the same traces.
class MonitorFeed {
  MonitorFeed({this.sampleRate = 250, int sweepSeconds = 6})
    : _gen = VitalsGenerator(sampleRate: sampleRate),
      _capno = CapnoGenerator(sampleRate: sampleRate),
      ecg = SweepBuffer(length: sampleRate * sweepSeconds, min: -0.6, max: 1.3),
      pleth = SweepBuffer(length: sampleRate * sweepSeconds, min: -0.1, max: 1.4),
      // CO2 scale: 0..60 mmHg; higher values are drawn at the top edge.
      co2 = SweepBuffer(length: sampleRate * sweepSeconds, min: -2, max: 60);

  final int sampleRate;
  int get sweepSeconds => ecg.length ~/ sampleRate;
  final VitalsGenerator _gen;
  final CapnoGenerator _capno;
  final SweepBuffer ecg;
  final SweepBuffer pleth;
  final SweepBuffer co2;
  int _sample = 0;
  late final _clock = SampleClock(sampleRate);
  LimbLead get lead => _gen.lead;
  set lead(LimbLead value) {
    if (value == lead) return;
    _gen.lead = value;
    ecg.clear();
  }

  double ecgGain = 1;
  void setSweep(int seconds) {
    for (final channel in [ecg, pleth, co2]) {
      channel.resize(sampleRate * seconds);
    }
  }

  /// Called on every R peak (beep, pulse indicator).
  set onBeat(void Function()? f) => _gen.onBeat = f;

  /// Generates [dt] of samples for [vitals] and repaints the traces.
  void generate(
    Duration dt,
    VitalSigns vitals, {
    CapnoProfile capnoProfile = CapnoProfile.normal,
    Set<SignalFault> faults = const {},
  }) {
    _gen.heartRate = vitals[Vital.heartRate];
    _capno.profile = capnoProfile;
    _capno.respRate = vitals[Vital.respRate];
    _capno.etco2 = vitals[Vital.etco2];
    final count = _clock.advance(dt);
    final motion = faults.contains(SignalFault.motion);
    final loose = faults.contains(SignalFault.electrode);
    final weak = faults.contains(SignalFault.perfusion);
    _gen.generate(count, (e, p) {
      final t = _sample++ / sampleRate;
      final noise = motion ? .22 * math.sin(19 * t) + .11 * math.sin(47 * t) : 0.0;
      final contact = loose && t % 2 < .85;
      ecg.push(contact ? .07 * math.sin(314 * t) : e * ecgGain + noise);
      pleth.push((weak ? .12 : 1) * p + noise);
    });
    _capno.generate(count, co2.push);
    ecg.commit();
    pleth.commit();
    co2.commit();
  }

  void dispose() {
    ecg.dispose();
    pleth.dispose();
    co2.dispose();
  }
}
