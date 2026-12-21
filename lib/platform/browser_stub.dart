import 'dart:async';

import 'package:resqsim_network/resqsim_network.dart';

class Browser {
  String monitorMode = 'native';
  bool get transportStyle => monitorMode == 'transport';
  String? _vent;
  String get ventMode => _vent ?? (transportStyle ? 'transport' : 'native');
  set ventMode(String mode) => _vent = mode;
  bool get ventTransport => ventMode == 'transport';

  bool _sound = false;

  bool get soundEnabled => _sound;
  bool wakeLockActive = false;

  void enableSound() {
    _sound = true;
    if (onIPad) {
      unawaited(
        stationChannel.invokeMethod<void>('sound', {'enabled': true}).catchError((Object e) {
          _sound = false;
        }),
      );
    }
  }

  void disableSound() {
    _sound = false;
    if (onIPad) unawaited(stationChannel.invokeMethod<void>('sound', {'enabled': false}));
  }

  double _flow = 0;
  void airflow(double flow) {
    if (!onIPad || !_sound || _flow == flow) return;
    _flow = flow;
    unawaited(stationChannel.invokeMethod<void>('flow', {'flow': flow}));
  }

  void stopAirflow() => airflow(0);
  void beep({double frequency = 880, double seconds = 0.07, double volume = 0.15}) {
    if (onIPad && _sound) {
      unawaited(
        stationChannel.invokeMethod<void>('beep', {'frequency': frequency, 'seconds': seconds, 'volume': volume}),
      );
    }
  }

  Future<bool> requestWakeLock() async {
    if (!onIPad) return false;
    await stationChannel.invokeMethod<void>('awake');
    return wakeLockActive = true;
  }

  bool get offlineReady => onIPad;
  bool get standalone => false;
}

void configureRelay() {}
