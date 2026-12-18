// No-op stand-in for [Browser] outside the browser (tests on the Dart VM).

class Browser {
  String monitorMode = 'native';
  bool get transportStyle => monitorMode == 'transport';
  String? _vent;
  String get ventMode => _vent ?? (transportStyle ? 'transport' : 'native');
  set ventMode(String mode) => _vent = mode;
  bool get ventTransport => ventMode == 'transport';

  bool _sound = false;

  bool get soundEnabled => _sound;
  bool get wakeLockActive => false;

  void enableSound() => _sound = true;
  void disableSound() => _sound = false;

  void airflow(double flow) {}
  void stopAirflow() {}
  void beep({double frequency = 880, double seconds = 0.07, double volume = 0.15}) {}

  Future<bool> requestWakeLock() async => false;

  bool get offlineReady => false;
  bool get standalone => false;
}

void configureRelay() {}
