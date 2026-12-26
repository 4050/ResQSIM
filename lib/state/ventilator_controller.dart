import 'package:flutter/foundation.dart';

import '../engine/vent_alarms.dart';
import '../engine/ventilator.dart';
import 'sweep_buffer.dart';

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
  VentSettings get active =>
      boostSeconds > 0 ? ventilator.settings.withValue(VentSetting.fio2, 100) : ventilator.settings;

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
    if (s.flow > 0.1) alarms.lastFlow = elapsed;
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
  VentAlarms alarms = VentAlarms();
  int get highPressure => alarms.limits[VentAlarm.highPressure]!;
  int get lowVolume => alarms.limits[VentAlarm.lowVolume]!;
  bool get pressureAlarm => alarms.active.contains(VentAlarm.highPressure);
  bool get volumeAlarm => alarms.active.contains(VentAlarm.lowVolume);
  void adjustLimit(bool pressure, int delta) =>
      adjustAlarm(pressure ? VentAlarm.highPressure : VentAlarm.lowVolume, delta);
  void setManualAlarms(Set<VentAlarm> next) {
    if (alarms.manual.length == next.length && alarms.manual.containsAll(next)) return;
    alarms.manual = Set.unmodifiable(next);
    notifyListeners();
  }

  void adjustAlarm(VentAlarm alarm, int delta) {
    alarms.adjust(alarm, delta);
    notifyListeners();
  }

  @override
  void notifyListeners() {
    alarms.update(ventilator, standby);
    super.notifyListeners();
  }

  Duration _boostUntil = Duration.zero;
  int _seconds(Duration until) => until <= elapsed ? 0 : ((until - elapsed).inMicroseconds / 1e6).ceil();
  int get boostSeconds => _seconds(_boostUntil);
  int get muteSeconds => _seconds(alarms.mutedUntil);
  void toggleBoost() {
    if (standby || paused) return;
    _boostUntil = boostSeconds > 0 ? Duration.zero : elapsed + const Duration(minutes: 2);
    notifyListeners();
  }

  void toggleMute() {
    alarms.mutedUntil = muteSeconds > 0 ? Duration.zero : elapsed + const Duration(minutes: 2);
    notifyListeners();
  }

  void manualBreath() {
    if (standby || !ventilator.manualBreath()) return;
    _finishLoop();
    notifyListeners();
  }

  List<VentSample> reference = const [];
  void toggleReference() {
    reference = reference.isEmpty ? lastLoop : const [];
    notifyListeners();
  }

  void toggleFault(VentFault fault) => setLungTo(lung.withFault(lung.fault == fault ? null : fault));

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
    _boostUntil = Duration.zero;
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

  /// Commit a complete instructor update before reporting measurements or alarms.
  void applyInstructorState({
    required Lung lung,
    required Set<VentAlarm> manual,
    required bool paused,
    required bool newSession,
  }) {
    if (newSession) {
      _reset();
    } else if (this.lung == lung && this.paused == paused && setEquals(alarms.manual, manual)) {
      return;
    }
    if (this.lung.disconnected != lung.disconnected) _clearDisplay();
    ventilator.lung = lung;
    alarms.manual = Set.unmodifiable(manual);
    if (paused != this.paused) paused ? ventilator.pause() : ventilator.resume();
    notifyListeners();
  }

  void reset() {
    _reset();
    notifyListeners();
  }

  void _reset() {
    ventilator.reset();
    _standby = false;
    alarms = VentAlarms();
    _boostUntil = Duration.zero;
    reference = const [];
    _clearDisplay();
    _draft = ventilator.settings;
  }

  @override
  void dispose() {
    pressure.dispose();
    flow.dispose();
    volume.dispose();
    super.dispose();
  }
}
