import 'dart:async';

import 'package:resqsim_network/resqsim_network.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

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
    _mix = silentBreath;
    if (onIPad) unawaited(stationChannel.invokeMethod<void>('sound', {'enabled': false}));
  }

  Future<void> playCuff(Duration offset) async {
    if (onIPad && _sound) {
      await stationChannel.invokeMethod<void>('cuff', {'offset': offset.inMicroseconds / 1e6});
    }
  }

  void stopCuff() {
    if (onIPad && _sound) unawaited(stationChannel.invokeMethod<void>('stopCuff'));
  }

  BreathMix _mix = silentBreath;
  void airflow(BreathMix mix) {
    if (!onIPad || !_sound || _mix == mix) return;
    _mix = mix;
    unawaited(
      stationChannel.invokeMethod<void>('flow', {
        'motor': mix.motor,
        'valve': mix.valve,
        'speed': mix.speed,
        'valveSpeed': mix.valveSpeed,
      }),
    );
  }

  void stopAirflow() => airflow(silentBreath);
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
