// Simulated mechanical ventilator with a single-compartment lung. Pure Dart:
// no Flutter, no browser, so it is unit-testable and can later run on its
// own iPad.
//
// Lung model: the equation of motion of the respiratory system for a single
// compartment (one resistance, one compliance), passive patient:
//
//   Paw = V / C + R * Flow + PEEP
//
// Source: standard single-compartment model, e.g. Hess D.R., Kacmarek R.M.,
// "Essentials of Mechanical Ventilation", chapter on respiratory mechanics.
// V is the volume above the end-expiratory lung volume at the set PEEP.
//
// Stage 1 (see the ventilator spec): passive patient only, modes VC-CMV and
// PC-CMV, no triggering, no alarms, no link to the patient monitor.

import 'dart:math' as math;

/// Ventilation mode.
enum VentMode {
  /// Volume-controlled continuous mandatory ventilation, constant flow.
  vcCmv,

  /// Pressure-controlled continuous mandatory ventilation.
  pcCmv,
}

/// A setting the student changes on the ventilator.
enum VentSetting {
  /// Tidal volume, mL (VC only).
  tidalVolume(min: 50, max: 1500, step: 10),

  /// Inspiratory pressure above PEEP, cmH2O (PC only).
  inspPressure(min: 0, max: 60, step: 1),

  /// Mandatory breaths per minute.
  rate(min: 4, max: 60, step: 1),

  /// Positive end-expiratory pressure, cmH2O.
  peep(min: 0, max: 30, step: 1),

  /// Inspiratory time, s.
  inspTime(min: 0.3, max: 3.0, step: 0.1),

  /// Inspired oxygen fraction, %. Shown and logged only; it does not change
  /// the lung mechanics.
  fio2(min: 21, max: 100, step: 1);

  const VentSetting({required this.min, required this.max, required this.step});

  /// Technical limits of the device controls, not clinical targets.
  final double min;
  final double max;

  /// Change made by one press of - or +.
  final double step;

  /// Clamps to the limits and rounds to [step], so repeated presses of
  /// 0.1 s do not drift (0.30000000000000004).
  double normalize(double value) {
    final steps = ((value.clamp(min, max) - min) / step).round();
    final v = min + steps * step;
    return double.parse(v.clamp(min, max).toStringAsFixed(2));
  }

  /// Whether this setting is used in [mode].
  bool usedIn(VentMode mode) => switch (this) {
    VentSetting.tidalVolume => mode == VentMode.vcCmv,
    VentSetting.inspPressure => mode == VentMode.pcCmv,
    _ => true,
  };
}

/// Mode plus every setting value.
class VentSettings {
  const VentSettings(this.mode, this._values);

  /// Starting settings for a new session.
  ///
  /// TODO(clinician): review these defaults before release. They are
  /// placeholders for an average adult, not taken from a guideline.
  factory VentSettings.initial() => const VentSettings(VentMode.vcCmv, {
    VentSetting.tidalVolume: 500,
    VentSetting.inspPressure: 15,
    VentSetting.rate: 14,
    VentSetting.peep: 5,
    VentSetting.inspTime: 1.0,
    VentSetting.fio2: 40,
  });

  final VentMode mode;
  final Map<VentSetting, double> _values;

  double operator [](VentSetting s) => _values[s]!;

  VentSettings withValue(VentSetting s, double value) => VentSettings(mode, {..._values, s: s.normalize(value)});

  VentSettings withMode(VentMode m) => VentSettings(m, _values);

  /// Length of one breath, s.
  double get cycleTime => 60 / this[VentSetting.rate];

  /// Inspiratory time actually used: never longer than the cycle minus a
  /// minimal expiration, so the machine always has an expiratory phase.
  double get effectiveInspTime => math.min(this[VentSetting.inspTime], cycleTime - minExpTime);

  /// Expiratory time, s.
  double get expTime => cycleTime - effectiveInspTime;

  /// Shortest expiration the machine allows, s.
  static const minExpTime = 0.2;

  /// I:E ratio as "1 : x" where x = Te / Ti.
  double get ieRatio => expTime / effectiveInspTime;

  @override
  bool operator ==(Object other) =>
      other is VentSettings && other.mode == mode && VentSetting.values.every((s) => other[s] == this[s]);

  @override
  int get hashCode => Object.hash(mode, Object.hashAll(VentSetting.values.map((s) => this[s])));
}

/// A lung property the instructor changes.
enum LungParam {
  /// Static compliance, mL/cmH2O.
  compliance(min: 5, max: 150, step: 1),

  /// Airway resistance, cmH2O/(L/s).
  resistance(min: 2, max: 50, step: 1);

  const LungParam({required this.min, required this.max, required this.step});

  final double min;
  final double max;
  final double step;

  double clamp(double v) => v.clamp(min, max).toDouble();
}

/// Lung mechanics of the simulated patient.
class Lung {
  const Lung({required this.compliance, required this.resistance});

  /// TODO(clinician): review. Placeholder values for a ventilated adult
  /// without lung disease.
  factory Lung.initial() => const Lung(compliance: 50, resistance: 10);

  /// mL/cmH2O.
  final double compliance;

  /// cmH2O/(L/s).
  final double resistance;

  double operator [](LungParam p) => switch (p) {
    LungParam.compliance => compliance,
    LungParam.resistance => resistance,
  };

  Lung withValue(LungParam p, double v) => switch (p) {
    LungParam.compliance => Lung(compliance: p.clamp(v), resistance: resistance),
    LungParam.resistance => Lung(compliance: compliance, resistance: p.clamp(v)),
  };

  /// Time constant R * C, s.
  double get timeConstant => resistance * compliance / 1000;

  @override
  bool operator ==(Object other) => other is Lung && other.compliance == compliance && other.resistance == resistance;

  @override
  int get hashCode => Object.hash(compliance, resistance);
}

/// One waveform sample.
class VentSample {
  const VentSample(this.pressure, this.flow, this.volume);

  /// Airway pressure, cmH2O.
  final double pressure;

  /// Flow, L/min; positive into the patient.
  final double flow;

  /// Volume delivered since the start of the current breath, mL.
  final double volume;
}

/// Values measured over the last complete breath.
class BreathMeasurements {
  const BreathMeasurements({
    required this.peakPressure,
    required this.plateauPressure,
    required this.meanPressure,
    required this.peep,
    required this.totalPeep,
    required this.exhaledVolume,
    required this.minuteVolume,
    required this.rate,
  });

  /// Ppeak, cmH2O.
  final double peakPressure;

  /// Pplat, cmH2O: end-inspiratory pressure without the resistive part, as
  /// with an inspiratory pause.
  final double plateauPressure;

  /// Pmean over the whole breath, cmH2O.
  final double meanPressure;

  /// Set PEEP that was in effect, cmH2O.
  final double peep;

  /// PEEP plus intrinsic PEEP from air left in the lung at end expiration,
  /// cmH2O.
  final double totalPeep;

  /// Vte, mL.
  final double exhaledVolume;

  /// MV, L/min.
  final double minuteVolume;

  /// Breaths per minute.
  final double rate;

  /// Intrinsic (auto) PEEP, cmH2O.
  double get autoPeep => totalPeep - peep;
}

/// The ventilator connected to the simulated lung.
///
/// Time only moves through [advance], so the model is deterministic. New
/// settings take effect at the start of the next breath, as on a real
/// machine; a lung change takes effect at once.
class Ventilator {
  Ventilator({VentSettings? settings, Lung? lung, this.sampleRate = 125})
    : settings = settings ?? VentSettings.initial(),
      lung = lung ?? Lung.initial(),
      _breath = settings ?? VentSettings.initial();

  /// Waveform samples per second.
  final int sampleRate;

  /// Integration sub-steps per sample.
  static const _subSteps = 4;

  /// Settings confirmed by the student, used from the next breath.
  VentSettings settings;

  /// Lung of the simulated patient; a change takes effect at once.
  Lung lung;

  /// Settings of the breath being delivered.
  VentSettings _breath;

  bool _paused = false;
  Duration _elapsed = Duration.zero;
  double _carry = 0;

  // Breath state.
  double _t = 0; // time since breath start, s
  double _volume = 0; // L above the PEEP volume
  double _startVolume = 0; // L at breath start
  double _peak = 0;
  double _endInspVolume = 0;
  double _pressureIntegral = 0;
  bool _inspDone = false;

  BreathMeasurements? _last;
  int _breaths = 0;

  bool get paused => _paused;

  Duration get elapsed => _elapsed;

  /// Number of completed breaths.
  int get breathCount => _breaths;

  /// Measurements of the last complete breath, null before the first one.
  BreathMeasurements? get measurements => _last;

  /// Whether the current breath is in inspiration.
  bool get inInspiration => _t < _breath.effectiveInspTime;

  void pause() => _paused = true;

  void resume() => _paused = false;

  /// Moves time by [dt] and calls [onSample] for each new waveform sample.
  /// Calls [onBreath] after each completed breath. Does nothing while paused.
  void advance(Duration dt, {void Function(VentSample)? onSample, void Function()? onBreath}) {
    if (_paused || dt <= Duration.zero) return;
    _elapsed += dt;
    _carry += dt.inMicroseconds / 1e6 * sampleRate;
    final count = _carry.floor();
    _carry -= count;
    for (var i = 0; i < count; i++) {
      VentSample? sample;
      for (var k = 0; k < _subSteps; k++) {
        if (_step(1 / (sampleRate * _subSteps))) onBreath?.call();
        sample = _sample;
      }
      onSample?.call(sample!);
    }
  }

  late VentSample _sample = VentSample(_breath[VentSetting.peep], 0, 0);

  /// One integration step of [h] seconds. Returns true when a breath ended.
  bool _step(double h) {
    final c = lung.compliance / 1000; // L/cmH2O
    final r = lung.resistance;
    final tau = r * c;
    final peep = _breath[VentSetting.peep];
    final ti = _breath.effectiveInspTime;
    final v0 = _volume;
    double pressure;

    if (_t < ti) {
      // Inspiration.
      switch (_breath.mode) {
        case VentMode.vcCmv:
          final flow = _breath[VentSetting.tidalVolume] / 1000 / ti; // L/s
          _volume += flow * h;
          pressure = _volume / c + r * flow + peep;
        case VentMode.pcCmv:
          // Constant pressure: exponential filling towards Pinsp * C.
          final target = _breath[VentSetting.inspPressure] * c;
          _volume = target + (_volume - target) * math.exp(-h / tau);
          pressure = peep + _breath[VentSetting.inspPressure];
      }
      _peak = math.max(_peak, pressure);
    } else {
      if (!_inspDone) {
        _inspDone = true;
        _endInspVolume = _volume;
      }
      // Passive expiration against the set PEEP.
      _volume = _volume * math.exp(-h / tau);
      pressure = peep;
    }

    final flowLps = (_volume - v0) / h;
    _sample = VentSample(pressure, flowLps * 60, (_volume - _startVolume) * 1000);
    _pressureIntegral += pressure * h;
    _t += h;

    if (_t >= _breath.cycleTime - 1e-9) {
      _endBreath(c);
      return true;
    }
    return false;
  }

  void _endBreath(double c) {
    final peep = _breath[VentSetting.peep];
    final vte = (_endInspVolume - _volume) * 1000;
    _last = BreathMeasurements(
      peakPressure: _peak,
      plateauPressure: _endInspVolume / c + peep,
      meanPressure: _pressureIntegral / _t,
      peep: peep,
      totalPeep: _volume / c + peep,
      exhaledVolume: vte,
      minuteVolume: vte * _breath[VentSetting.rate] / 1000,
      rate: _breath[VentSetting.rate],
    );
    _breaths++;
    _breath = settings;
    _t = 0;
    _startVolume = _volume;
    _peak = 0;
    _pressureIntegral = 0;
    _inspDone = false;
  }

  /// New session: initial settings and lung, empty lung, clock at zero.
  void reset() {
    settings = VentSettings.initial();
    lung = Lung.initial();
    _paused = false;
    _elapsed = Duration.zero;
    restartBreath();
  }

  /// Drop the partial cycle on standby while preserving the simulation clock.
  void restartBreath() {
    _breath = settings;
    _carry = 0;
    _t = 0;
    _volume = 0;
    _startVolume = 0;
    _peak = 0;
    _endInspVolume = 0;
    _pressureIntegral = 0;
    _inspDone = false;
    _last = null;
    _breaths = 0;
    _sample = VentSample(_breath[VentSetting.peep], 0, 0);
  }
}

/// A number shown in the ventilator's monitoring column.
enum VentReading {
  peakPressure,
  plateauPressure,
  meanPressure,
  peep,
  exhaledVolume,
  minuteVolume,
  rate,
  ieRatio,
  fio2;

  /// Value of this reading, or null before the first complete breath for
  /// the measured ones. Set values (I:E, FiO2) come from [settings].
  double? valueFrom(BreathMeasurements? m, VentSettings settings) => switch (this) {
    VentReading.peakPressure => m?.peakPressure,
    VentReading.plateauPressure => m?.plateauPressure,
    VentReading.meanPressure => m?.meanPressure,
    VentReading.peep => m?.peep,
    VentReading.exhaledVolume => m?.exhaledVolume,
    VentReading.minuteVolume => m?.minuteVolume,
    VentReading.rate => m?.rate,
    VentReading.ieRatio => settings.ieRatio,
    VentReading.fio2 => settings[VentSetting.fio2],
  };

  /// Decimal places when shown.
  int get decimals => switch (this) {
    VentReading.minuteVolume || VentReading.ieRatio => 1,
    _ => 0,
  };
}

/// Formats a setting value for display: one decimal for times, whole
/// numbers otherwise.
String formatSetting(VentSetting s, double v) =>
    s == VentSetting.inspTime ? v.toStringAsFixed(1) : v.round().toString();
