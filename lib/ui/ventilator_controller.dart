import 'package:flutter/foundation.dart';

import '../engine/ventilator.dart';
import 'sweep_trace.dart';

/// Wraps the engine's [Ventilator] for the UI: owns the waveform buffers and
/// the student's not yet confirmed settings ([draft]).
///
/// Listeners are notified after every user action, after every breath (new
/// measurements) and otherwise at most every [refreshInterval].
class VentilatorController extends ChangeNotifier {
  VentilatorController({
    this.sampleRate = 125,
    this.sweepSeconds = 8,
    this.refreshInterval = const Duration(milliseconds: 250),
  }) : ventilator = Ventilator(sampleRate: sampleRate),
       // Scales: pressure -5..50 cmH2O, flow -90..90 L/min, volume
       // -50..900 mL. Values outside are drawn at the edge.
       pressure = SweepBuffer(length: sampleRate * sweepSeconds, min: -5, max: 50),
       flow = SweepBuffer(length: sampleRate * sweepSeconds, min: -90, max: 90),
       volume = SweepBuffer(length: sampleRate * sweepSeconds, min: -50, max: 900) {
    _draft = ventilator.settings;
  }

  final int sampleRate;
  final int sweepSeconds;
  final Duration refreshInterval;
  final Ventilator ventilator;
  final SweepBuffer pressure;
  final SweepBuffer flow;
  final SweepBuffer volume;

  late VentSettings _draft;
  Duration _sinceNotify = Duration.zero;

  /// Settings the student is editing; they reach the machine on [confirm].
  VentSettings get draft => _draft;

  /// Settings the machine uses.
  VentSettings get active => ventilator.settings;

  /// Whether the student changed something that is not confirmed yet.
  bool get hasDraft => _draft != ventilator.settings;

  BreathMeasurements? get measurements => ventilator.measurements;
  Lung get lung => ventilator.lung;
  bool get paused => ventilator.paused;
  Duration get elapsed => ventilator.elapsed;

  /// Called once per frame by the ventilator screen.
  void advance(Duration dt) {
    if (ventilator.paused) return;
    var breathEnded = false;
    ventilator.advance(dt, onSample: _push, onBreath: () => breathEnded = true);
    pressure.commit();
    flow.commit();
    volume.commit();
    _sinceNotify += dt;
    if (breathEnded || _sinceNotify >= refreshInterval) {
      _sinceNotify = Duration.zero;
      notifyListeners();
    }
  }

  void _push(VentSample s) {
    pressure.push(s.pressure);
    flow.push(s.flow);
    volume.push(s.volume);
  }

  // Student actions.

  void editMode(VentMode mode) {
    _draft = _draft.withMode(mode);
    notifyListeners();
  }

  /// Changes [setting] by [steps] presses of - (negative) or + (positive).
  void editSetting(VentSetting setting, int steps) {
    _draft = _draft.withValue(setting, _draft[setting] + steps * setting.step);
    notifyListeners();
  }

  void confirm() {
    ventilator.settings = _draft;
    notifyListeners();
  }

  void discardDraft() {
    _draft = ventilator.settings;
    notifyListeners();
  }

  // Instructor actions.

  void setLung(LungParam param, double value) {
    ventilator.lung = ventilator.lung.withValue(param, value.roundToDouble());
    notifyListeners();
  }

  /// Replaces the whole lung (from the instructor tablet).
  void setLungTo(Lung lung) {
    ventilator.lung = lung;
    notifyListeners();
  }

  void togglePause() {
    ventilator.paused ? ventilator.resume() : ventilator.pause();
    notifyListeners();
  }

  void reset() {
    ventilator.reset();
    _draft = ventilator.settings;
    notifyListeners();
  }

  @override
  void dispose() {
    pressure.dispose();
    flow.dispose();
    volume.dispose();
    super.dispose();
  }
}
