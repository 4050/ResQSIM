import '../engine/patient.dart';

/// Local cuff timing follows simulation time, including instructor pauses.
class Cuff {
  static const cycle = Duration(seconds: 8);
  Duration? _started;
  Duration? measuredAt;
  Duration? _last;
  int minutes = 0;
  String? reading;
  bool get busy => _started != null;

  void start(Duration now) {
    _started = now;
  }

  void reset() {
    _started = null;
    measuredAt = null;
    reading = null;
    minutes = 0;
    _last = null;
  }

  bool update(Duration now, VitalSigns vitals) {
    if (_last != null && now < _last!) {
      reset();
      _last = now;
      return true;
    }
    _last = now;
    if (!busy && minutes > 0 && (measuredAt == null || now - measuredAt! >= Duration(minutes: minutes))) {
      start(now);
      return true;
    }
    if (!busy || now - _started! < cycle) return false;
    reading = '${vitals[Vital.systolic].round()}/${vitals[Vital.diastolic].round()}';
    measuredAt = now;
    _started = null;
    return true;
  }
}
