// No-op stand-in for [Browser] outside the browser (tests on the Dart VM).

class Browser {
  String monitorMode = 'classic';
  bool get transportStyle => monitorMode == 'transport';
  bool? _vent;
  bool get ventTransport => _vent ?? transportStyle;
  set ventTransport(bool value) => _vent = value;
  bool _sound = false;

  bool get soundEnabled => _sound;
  bool get wakeLockActive => false;

  void enableSound() => _sound = true;
  void disableSound() => _sound = false;

  void beep({double frequency = 880, double seconds = 0.07, double volume = 0.15}) {}

  Future<bool> requestWakeLock() async => false;

  bool get offlineReady => false;
  bool get standalone => false;
}
