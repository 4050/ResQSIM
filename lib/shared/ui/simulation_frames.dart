import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// A screen owns one ticker. Network and controller listeners stay attached
/// while rendering is idle so remote resume commands can wake the screen.
class SimulationFrames with WidgetsBindingObserver {
  SimulationFrames(TickerProvider provider, this._onFrame, this._onIdle) {
    _ticker = provider.createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
  }

  final void Function(Duration elapsed, Duration delta) _onFrame;
  final VoidCallback _onIdle;
  late final Ticker _ticker;
  Duration _previous = Duration.zero;
  bool _enabled = false;
  AppLifecycleState? _state = WidgetsBinding.instance.lifecycleState;

  bool get visible => _state == null || _state == AppLifecycleState.resumed || _state == AppLifecycleState.inactive;
  bool get audible => _state == null || _state == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _state = state;
    if (state == AppLifecycleState.inactive && _ticker.isActive) _onIdle();
    update(_enabled);
  }

  void update(bool enabled) {
    _enabled = enabled;
    final run = enabled && visible;
    if (run == _ticker.isActive) return;
    if (run) {
      _previous = Duration.zero;
      _ticker.start();
    } else {
      _ticker.stop();
      _onIdle();
    }
  }

  void _tick(Duration elapsed) {
    final delta = elapsed - _previous;
    _previous = elapsed;
    const limit = Duration(milliseconds: 100);
    _onFrame(elapsed, delta > limit ? limit : delta);
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
  }
}
