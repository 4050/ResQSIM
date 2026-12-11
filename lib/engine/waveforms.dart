// Генераторы кривых монитора. Чистый Dart: без Flutter и без браузера,
// поэтому их можно тестировать обычными unit-тестами и переносить куда угодно.

import 'dart:math' as math;

/// Одна гауссова волна: амплитуда, центр и ширина в секундах.
class _Wave {
  const _Wave(this.amp, this.center, this.width);
  final double amp;
  final double center;
  final double width;

  double at(double t) {
    final d = (t - center) / width;
    return amp * math.exp(-0.5 * d * d);
  }
}

/// Форма одного синусового комплекса P-QRS-T.
///
/// [t] — время от начала кардиоцикла, [rr] — длительность цикла (с).
/// QRS не зависит от частоты, интервал QT растёт с RR (по Базетту),
/// поэтому на тахикардии T подтягивается к QRS, как на настоящей ЭКГ.
/// Значение в милливольтах, R ≈ 1 мВ.
double sinusBeat(double t, double rr) {
  final qtScale = math.sqrt(rr.clamp(0.25, 2.0));
  final waves = <_Wave>[
    const _Wave(0.15, 0.10, 0.025), // P
    const _Wave(-0.12, 0.190, 0.010), // Q
    const _Wave(1.05, 0.210, 0.011), // R
    const _Wave(-0.25, 0.232, 0.011), // S
    _Wave(0.30, 0.21 + 0.25 * qtScale, 0.045 * qtScale), // T
  ];
  var v = 0.0;
  for (final w in waves) {
    v += w.at(t);
  }
  return v;
}

/// Время от начала цикла до пика R (с). Нужно для синхронизации
/// пульсовой волны и звукового сигнала с QRS.
const double rPeakTime = 0.21;

/// Пульсовая волна SpO2 (плетизмограмма) через [t] секунд после пика R.
/// Значение 0…1.
double plethPulse(double t) {
  const delay = 0.20; // волна доходит до пальца позже, чем R на ЭКГ
  final s = t - delay;
  if (s < -0.2) return 0; // хвост гауссианы здесь уже ничтожен, без ступеньки
  final systolic = math.exp(-0.5 * math.pow((s - 0.12) / 0.07, 2));
  final dicrotic = 0.35 * math.exp(-0.5 * math.pow((s - 0.36) / 0.08, 2));
  return systolic + dicrotic;
}

/// Потоковый генератор ЭКГ и пульсовой волны с заданной частотой отсчётов.
///
/// Новая ЧСС применяется со следующего комплекса, без рывков на экране.
class VitalsGenerator {
  VitalsGenerator({this.sampleRate = 250, double heartRate = 75}) {
    this.heartRate = heartRate;
    _rr = 60 / _heartRate;
  }

  final int sampleRate;
  double _heartRate = 75;
  late double _rr;
  double _tInBeat = 0;
  double? _sinceLastR;
  double? _sinceBeforeLastR;

  /// Вызывается на каждом пике R (для звука и мигания сердечка).
  void Function()? onBeat;

  double get heartRate => _heartRate;
  set heartRate(double bpm) => _heartRate = bpm.clamp(20, 250);

  /// Генерирует [count] отсчётов и вызывает [emit](ecg, pleth) для каждого.
  void generate(int count, void Function(double ecg, double pleth) emit) {
    final dt = 1 / sampleRate;
    for (var i = 0; i < count; i++) {
      final before = _tInBeat;
      _tInBeat += dt;
      if (before < rPeakTime && _tInBeat >= rPeakTime) {
        _sinceBeforeLastR = _sinceLastR;
        _sinceLastR = 0;
        onBeat?.call();
      }
      if (_tInBeat >= _rr) {
        _tInBeat -= _rr;
        _rr = 60 / _heartRate;
      }
      if (_sinceLastR != null) _sinceLastR = _sinceLastR! + dt;
      if (_sinceBeforeLastR != null) _sinceBeforeLastR = _sinceBeforeLastR! + dt;

      final ecg = sinusBeat(_tInBeat, _rr);
      var pleth = 0.0;
      if (_sinceLastR != null) pleth += plethPulse(_sinceLastR!);
      if (_sinceBeforeLastR != null) pleth += plethPulse(_sinceBeforeLastR!);
      emit(ecg, pleth);
    }
  }
}
