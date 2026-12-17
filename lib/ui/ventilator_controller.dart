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
    if (ventilator.paused || standby) return;
    var breathEnded = false;
    ventilator.advance(
      dt,
      onSample: _push,
      onBreath: () {
        _endPending = true;
        breathEnded = true;
      },
    );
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
    if (!lung.disconnected) _samples.add(s);
    if (_endPending) {
      _finishLoop();
      _endPending = false;
    }
    pressure.push(s.pressure);
    flow.push(s.flow);
    volume.push(s.volume);
  }

  bool _standby = false;
  bool get standby => _standby;
  int highPressure = 40;
  int lowVolume = 200;
  bool get pressureAlarm => (measurements?.peakPressure ?? 0) > highPressure;
  bool get volumeAlarm => measurements != null && measurements!.exhaledVolume < lowVolume;

  void adjustLimit(bool pressure, int delta) {
    if (pressure) {
      highPressure = (highPressure + delta).clamp(5, 100).toInt();
    } else {
      lowVolume = (lowVolume + delta * 10).clamp(0, 1500).toInt();
    }
    notifyListeners();
  }

  void _clearDisplay() {
    pressure.clear();
    flow.clear();
    volume.clear();
    _endPending = false;
    _samples.clear();
    lastLoop = const [];
  }

  void setStandby(bool value) {
    if (value == _standby) return;
    _standby = value;
    ventilator.restartBreath();
    _clearDisplay();
    notifyListeners();
  }

  bool _endPending = false;
  final List<VentSample> _samples = [];
  List<VentSample> lastLoop = const [];
  void _finishLoop() {
    lastLoop = List.unmodifiable(_samples);
    _samples.clear();
  }

  void hold(BreathHold phase) {
    if (standby || paused) return;
    if (ventilator.requested == phase) {
      ventilator.cancelHold();
    } else {
      ventilator.requestHold(phase);
    }
    notifyListeners();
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
    setLungTo(ventilator.lung.withValue(param, value.roundToDouble()));
  }

  /// Replaces the whole lung (from the instructor tablet).
  void setLungTo(Lung lung) {
    if (this.lung.disconnected != lung.disconnected) _clearDisplay();
    ventilator.lung = lung;
    notifyListeners();
  }

  void togglePause() {
    ventilator.paused ? ventilator.resume() : ventilator.pause();
    notifyListeners();
  }

  void reset() {
    ventilator.reset();
    _standby = false;
    highPressure = 40;
    lowVolume = 200;
    _clearDisplay();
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
