// Bridge to browser features: sound, keeping the screen awake, offline status.
// The project targets the web only, so package:web is imported directly.

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:resqsim_ventilation/resqsim_ventilation.dart';
import 'package:web/web.dart' as web;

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
    stopCuff();
    _cuffBuffer = null;
    stopAirflow();
    _audio?.close();
    _audio = null;
    _buffers = null;
    _failed = false;
  }

  Future<List<web.AudioBuffer>>? _buffers;
  final _layers = <(web.AudioBufferSourceNode, web.GainNode)>[];
  BreathMix? _mix;
  bool _loading = false;

  Future<web.AudioBuffer> _sample(web.AudioContext ctx, String name) async {
    final bytes = await rootBundle.load('assets/$name.wav');
    final copy = Uint8List.fromList(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
    return ctx.decodeAudioData(copy.buffer.toJS).toDart;
  }

  Future<web.AudioBuffer>? _cuffBuffer;
  web.AudioBufferSourceNode? _cuffSource;
  int _cuffGeneration = 0;

  void stopCuff() {
    _cuffGeneration++;
    _cuffSource?.stop();
    _cuffSource?.disconnect();
    _cuffSource = null;
  }

  Future<void> playCuff(Duration offset) async {
    stopCuff();
    final ctx = _audio;
    if (ctx == null) return;
    final generation = _cuffGeneration;
    final start = ctx.currentTime;
    try {
      final sample = await (_cuffBuffer ??= _sample(ctx, 'monitor/cuff'));
      if (generation != _cuffGeneration || ctx != _audio) return;
      final position = offset.inMicroseconds / 1e6 + ctx.currentTime - start;
      if (position >= sample.duration) return;
      final source = ctx.createBufferSource();
      source.buffer = sample;
      source.connect(ctx.destination);
      source.start(0, position);
      _cuffSource = source;
    } catch (error) {
      if (ctx == _audio) _cuffBuffer = null;
      debugPrint('Cuff audio unavailable: $error');
    }
  }

  Future<void> _startLayers(web.AudioContext ctx) async {
    _loading = true;
    try {
      final samples = await (_buffers ??= Future.wait([_sample(ctx, 'vent/blower'), _sample(ctx, 'vent/valve')]));
      if (_mix == null || ctx != _audio) return;
      for (final buffer in samples) {
        final source = ctx.createBufferSource();
        source.buffer = buffer;
        source.loop = true;
        final gain = ctx.createGain();
        gain.gain.value = 0;
        source.connect(gain);
        gain.connect(ctx.destination);
        source.start();
        _layers.add((source, gain));
      }
      _updateLayers(ctx, _mix!);
    } catch (error) {
      // Missing assets must not disable alarm playback or retry every frame.
      if (ctx != _audio) return;
      stopAirflow();
      _failed = true;
      debugPrint('Ventilation audio unavailable: $error');
    } finally {
      _loading = false;
    }
  }

  bool _failed = false;
  void airflow(BreathMix mix) {
    final ctx = _audio;
    if (ctx == null || _failed) return;
    if (_layers.isNotEmpty && mix == _mix) return;
    _mix = mix;
    if (_layers.isEmpty) {
      if (!_loading) _startLayers(ctx);
      return;
    }
    _updateLayers(ctx, mix);
  }

  void _updateLayers(web.AudioContext ctx, BreathMix mix) {
    final now = ctx.currentTime;
    for (final (i, (source, gain)) in _layers.indexed) {
      final motor = i == 0;
      source.playbackRate.setTargetAtTime(motor ? mix.speed : mix.valveSpeed, now, motor ? .09 : .03);
      gain.gain.setTargetAtTime(motor ? mix.motor : mix.valve, now, motor ? .055 : .018);
    }
  }

  void stopAirflow() {
    _mix = null;
    for (final (source, gain) in _layers) {
      source.stop();
      source.disconnect();
      gain.disconnect();
    }
    _layers.clear();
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
