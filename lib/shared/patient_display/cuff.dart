import '../../engine/patient.dart';

/// Local cuff timing follows simulation time, including instructor pauses.
class Cuff {
  static const cycle = Duration(seconds: 8);
  Duration? _started;
  Duration? measuredAt;
  Duration? _last;
  int minutes = 0;
  final history = <({Duration at, String value})>[];
  String? reading;
  bool get busy => _started != null;

  Duration? position(Duration now) {
    final start = _started;
    if (start == null || now < start || now - start >= cycle) return null;
    return now - start;
  }

  void start(Duration now) {
    _started = now;
  }

  void disconnect() {
    _started = null;
    measuredAt = null;
    reading = null;
  }

  void reset() {
    _started = null;
    measuredAt = null;
    history.clear();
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
    history.insert(0, (at: now, value: reading!));
    if (history.length > 30) history.removeLast();
    _started = null;
    return true;
  }
}
