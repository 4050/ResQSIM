// Мостик к возможностям браузера: звук, «не гасить экран», офлайн-статус.
// Проект собирается только под веб, поэтому package:web подключён напрямую.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

class Browser {
  web.AudioContext? _audio;
  web.WakeLockSentinel? _wakeLock;

  bool get soundEnabled => _audio != null;
  bool get wakeLockActive => _wakeLock != null && !_wakeLock!.released;

  /// Safari разрешает звук только после касания экрана, поэтому
  /// вызывать из обработчика нажатия кнопки.
  void enableSound() {
    _audio ??= web.AudioContext();
    _audio!.resume();
  }

  void disableSound() {
    _audio?.close();
    _audio = null;
  }

  /// Короткий тон, например на каждый QRS.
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
    osc.start(now);
    osc.stop(now + seconds);
  }

  /// Не давать экрану гаснуть. Возвращает false, если браузер не позволил
  /// (на iPad в установленной PWA нужна iPadOS 18.4 или новее).
  Future<bool> requestWakeLock() async {
    try {
      _wakeLock = await web.window.navigator.wakeLock.request('screen').toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// true, когда страницей управляет наш service worker, то есть
  /// приложение уже закэшировано и откроется без интернета.
  bool get offlineReady => web.window.navigator.serviceWorker.controller != null;

  /// true, если запущено с экрана «Домой» как отдельное приложение.
  bool get standalone =>
      web.window.matchMedia('(display-mode: standalone)').matches;
}
