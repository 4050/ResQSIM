/// Training sounds. Alarm timing is independent of the presence of QRS beats.
class MonitorAudio {
  static const silence = Duration(minutes: 2);
  Duration? _until;
  Duration _last = Duration.zero;
  Duration? _next;
  bool _second = false;

  static double pitch(double? saturation) {
    if (saturation == null) return 880;
    return 440 + (saturation.clamp(70, 100) - 70) * 16.0;
  }

  int remaining(Duration now) {
    final until = _until;
    if (until == null || now >= until) return 0;
    return ((until - now).inMicroseconds / Duration.microsecondsPerSecond).ceil();
  }

  void toggle(Duration now) {
    _until = remaining(now) > 0 ? null : now + silence;
    _next = null;
  }

  /// Use simulation time for silence, local time for spacing the two tones.
  double? tick(Duration now, Duration clock, {required bool audible}) {
    if (now < _last) {
      _until = null;
      _next = null;
    }
    _last = now;
    if (!audible || remaining(now) > 0) {
      _next = null;
      return null;
    }
    if (_next == null) _second = false;
    if (_next != null && clock < _next!) return null;
    final frequency = _second ? 1560.0 : 1320.0;
    _next = clock + Duration(milliseconds: _second ? 2760 : 240);
    _second = !_second;
    return frequency;
  }
}
