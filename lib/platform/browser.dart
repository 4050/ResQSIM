// Bridge to browser features: sound, keeping the screen awake, offline status.
// The project targets the web only, so package:web is imported directly.

import 'dart:js_interop';
import 'dart:math' as math;

import 'package:web/web.dart' as web;

@JS('resqRelaySetup')
external void _configureRelay();

void configureRelay() => _configureRelay();

class Browser {
  static const _styleKey = 'resqsim.display.v1';
  bool get transportStyle => monitorMode == 'transport';
  String get monitorMode {
    try {
      return web.window.localStorage.getItem(_styleKey) ?? 'native';
    } catch (_) {
      return 'native';
    }
  }

  set monitorMode(String mode) {
    try {
      web.window.localStorage.setItem(_styleKey, mode);
    } catch (_) {
      // Private browsing can restrict storage. The in-memory selection still works.
    }
  }

  String get ventMode {
    try {
      final saved = web.window.localStorage.getItem('resqsim.ventStyle.v1');
      return saved ?? (transportStyle ? 'transport' : 'native');
    } catch (_) {
      return transportStyle ? 'transport' : 'native';
    }
  }

  set ventMode(String mode) {
    try {
      web.window.localStorage.setItem('resqsim.ventStyle.v1', mode);
    } catch (_) {
      // The in-memory choice still works when storage is restricted.
    }
  }

  web.AudioContext? _audio;
  web.WakeLockSentinel? _wakeLock;

  bool get soundEnabled => _audio != null;
  bool get wakeLockActive => _wakeLock != null && !_wakeLock!.released;

  /// Safari only allows audio after a user gesture, so call this
  /// from a tap handler.
  void enableSound() {
    _audio ??= web.AudioContext();
    _audio!.resume();
  }

  void disableSound() {
    stopAirflow();
    _audio?.close();
    _audio = null;
  }

  web.AudioBufferSourceNode? _noise;
  web.BiquadFilterNode? _filter;
  web.GainNode? _level;
  double _lastFlow = 0;

  /// One reusable filtered noise source. No sound files or network requests.
  void airflow(double flow) {
    final ctx = _audio;
    if (ctx == null || !flow.isFinite) return;
    if (flow.abs() < .5) flow = 0;
    if (flow == _lastFlow) return;
    _lastFlow = flow;
    if (_noise == null) {
      final rate = ctx.sampleRate;
      final buffer = ctx.createBuffer(1, (rate * 2).round(), rate);
      final samples = buffer.getChannelData(0).toDart;
      final random = math.Random(43);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = random.nextDouble() * 2 - 1;
      }
      final noise = ctx.createBufferSource();
      noise.buffer = buffer;
      noise.loop = true;
      final filter = ctx.createBiquadFilter();
      filter.type = 'bandpass';
      filter.Q.value = .8;
      final level = ctx.createGain();
      level.gain.value = 0;
      noise.connect(filter);
      filter.connect(level);
      level.connect(ctx.destination);
      noise.start();
      _noise = noise;
      _filter = filter;
      _level = level;
    }
    final strength = math.sqrt((flow.abs() / 65).clamp(0.0, 1.0));
    final now = ctx.currentTime;
    final inhale = flow > 0;
    _filter!.frequency.setTargetAtTime((inhale ? 850 : 360) + strength * (inhale ? 900 : 530), now, .04);
    _level!.gain.setTargetAtTime(strength * (inhale ? .18 : .14), now, .035);
  }

  void stopAirflow() {
    _noise?.stop();
    _noise?.disconnect();
    _filter?.disconnect();
    _level?.disconnect();
    _noise = null;
    _filter = null;
    _level = null;
    _lastFlow = 0;
  }

  /// Short tone, e.g. on every QRS.
  void beep({double frequency = 880, double seconds = 0.07, double volume = 0.15}) {
    final ctx = _audio;
    if (ctx == null) return;
    final osc = ctx.createOscillator();
    final gain = ctx.createGain();
    osc.frequency.value = frequency;
    gain.gain.value = volume;
    osc.connect(gain);
    gain.connect(ctx.destination);
    final now = ctx.currentTime;
    gain.gain.setValueAtTime(0, now);
    gain.gain.linearRampToValueAtTime(volume, now + seconds * .08);
    gain.gain.setValueAtTime(volume, now + seconds * .8);
    gain.gain.linearRampToValueAtTime(0, now + seconds);
    osc.start(now);
    osc.stop(now + seconds);
  }

  /// Keeps the screen awake. Returns false if the browser refused
  /// (an installed PWA on iPad needs iPadOS 18.4 or later).
  Future<bool> requestWakeLock() async {
    try {
      _wakeLock = await web.window.navigator.wakeLock.request('screen').toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// True once our service worker controls the page, i.e. the app is
  /// cached and will start without internet.
  bool get offlineReady => web.window.navigator.serviceWorker.controller != null;

  /// True when launched from the Home Screen as a standalone app.
  bool get standalone => web.window.matchMedia('(display-mode: standalone)').matches;
}
