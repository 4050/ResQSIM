// Bridge to browser features: sound, keeping the screen awake, offline status.
// The project targets the web only, so package:web is imported directly.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

class Browser {
  static const _styleKey = 'resqsim.display.v1';
  bool get transportStyle => monitorMode == 'transport';
  String get monitorMode {
    try {
      return web.window.localStorage.getItem(_styleKey) ?? 'classic';
    } catch (_) {
      return 'classic';
    }
  }

  set monitorMode(String mode) {
    try {
      web.window.localStorage.setItem(_styleKey, mode);
    } catch (_) {
      // Private browsing can restrict storage. The in-memory selection still works.
    }
  }

  bool get ventTransport {
    try {
      final saved = web.window.localStorage.getItem('resqsim.ventStyle.v1');
      return saved == null ? transportStyle : saved == 'transport';
    } catch (_) {
      return transportStyle;
    }
  }

  set ventTransport(bool enabled) {
    try {
      web.window.localStorage.setItem('resqsim.ventStyle.v1', enabled ? 'transport' : 'classic');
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
    _audio?.close();
    _audio = null;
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
