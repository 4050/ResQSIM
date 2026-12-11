import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'engine/waveforms.dart';
import 'l10n/strings.dart';
import 'platform/browser.dart';
import 'ui/sweep_trace.dart';

void main() {
  runApp(const ResQSimApp());
}

const _bg = Color(0xFF000000);
const _ecgColor = Color(0xFF3DDC84);
const _plethColor = Color(0xFF4FC3F7);
const _simColor = Color(0xFFFFA726);
const _dim = Color(0xFF9E9E9E);

class ResQSimApp extends StatelessWidget {
  const ResQSimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: 'ResQSim',
      color: _bg,
      debugShowCheckedModeBanner: false,
      textStyle: const TextStyle(fontFamily: 'Roboto', color: Color(0xFFFFFFFF)),
      builder: (context, _) => const MonitorScreen(),
    );
  }
}

/// Week 1: test monitor screen for checking Flutter Web on iPad.
/// Sweeping ECG and SpO2, FPS counter, sound, wake lock, offline status.
class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key});

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen>
    with SingleTickerProviderStateMixin {
  static const _sampleRate = 250;
  static const _sweepSeconds = 6;

  final _gen = VitalsGenerator(sampleRate: _sampleRate, heartRate: 75);
  final _ecg = SweepBuffer(length: _sampleRate * _sweepSeconds, min: -0.6, max: 1.3);
  final _pleth = SweepBuffer(length: _sampleRate * _sweepSeconds, min: -0.1, max: 1.4);
  final _browser = Browser();
  final _fps = ValueNotifier<int>(0);
  final _beat = ValueNotifier<bool>(false);

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _carry = 0;
  int _frames = 0;
  Duration _fpsWindowStart = Duration.zero;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
    _gen.onBeat = () {
      _beat.value = true;
      _browser.beep();
      Future.delayed(const Duration(milliseconds: 120), () => _beat.value = false);
    };
    _ticker = createTicker(_onTick)..start();
    // Offline status changes once the service worker takes control of the page.
    _statusTimer = Timer.periodic(const Duration(seconds: 2), (_) => setState(() {}));
  }

  void _onTick(Duration elapsed) {
    var dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (dt > 0.1) dt = 0.1; // don't catch up on seconds after the tab was hidden

    _carry += dt * _sampleRate;
    final count = _carry.floor();
    _carry -= count;
    _gen.generate(count, (e, p) {
      _ecg.push(e);
      _pleth.push(p);
    });
    _ecg.commit();
    _pleth.commit();

    _frames++;
    if (elapsed - _fpsWindowStart >= const Duration(seconds: 1)) {
      _fps.value = _frames;
      _frames = 0;
      _fpsWindowStart = elapsed;
    }
  }

  void _changeHr(double delta) => setState(() => _gen.heartRate += delta);

  @override
  void dispose() {
    _ticker.dispose();
    _statusTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _bg,
      child: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(child: SweepTrace(buffer: _ecg, color: _ecgColor, label: strings.ecgLead)),
                        Expanded(child: SweepTrace(buffer: _pleth, color: _plethColor, label: strings.pleth)),
                      ],
                    ),
                  ),
                  SizedBox(width: 220, child: _numbers()),
                ],
              ),
            ),
            _controls(),
          ],
        ),
      ),
    );
  }

  Widget _topBar() {
    final offline = _browser.offlineReady ? strings.offlineReady : strings.offlineNotReady;
    final mode = _browser.standalone ? strings.modePwa : strings.modeBrowser;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Text(strings.simulationLabel,
              style: const TextStyle(color: _simColor, fontWeight: FontWeight.w700, fontSize: 16)),
          const Spacer(),
          ValueListenableBuilder<int>(
            valueListenable: _fps,
            builder: (_, fps, _) => Text(strings.fps(fps),
                style: TextStyle(color: fps >= 55 ? _ecgColor : _simColor, fontSize: 14)),
          ),
          const SizedBox(width: 16),
          Text('$mode · $offline', style: const TextStyle(color: _dim, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _numbers() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _vital(strings.heartRate, '${_gen.heartRate.round()}', _ecgColor, heart: true),
        ),
        Expanded(child: _vital(strings.spo2, '98', _plethColor)),
      ],
    );
  }

  Widget _vital(String name, String value, Color color, {bool heart = false}) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(name, style: TextStyle(color: color, fontSize: 16)),
            if (heart)
              ValueListenableBuilder<bool>(
                valueListenable: _beat,
                // Pulse indicator is drawn, not a glyph: ♥ is missing from the bundled
                // font, and Flutter would fetch an emoji font from the internet.
                builder: (_, on, _) => Container(
                  margin: const EdgeInsets.only(left: 10),
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? color : const Color(0x00000000),
                  ),
                ),
              ),
          ]),
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 96)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _controls() {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          _Button(strings.hrMinus10, () => _changeHr(-10)),
          _Button(strings.hrPlus10, () => _changeHr(10)),
          const Spacer(),
          _Button(_browser.soundEnabled ? strings.soundOn : strings.soundOff, () {
            setState(() => _browser.soundEnabled
                ? _browser.disableSound()
                : _browser.enableSound());
          }),
          _Button(_browser.wakeLockActive ? strings.screenKeptOn : strings.keepScreenOn, () async {
            final ok = await _browser.requestWakeLock();
            if (mounted) setState(() {});
            if (!ok) debugPrint('Wake Lock unavailable');
          }),
        ],
      ),
    );
  }
}

/// Plain button without Material: large touch target for iPad.
class _Button extends StatelessWidget {
  const _Button(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 120),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFF616161)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(label, style: const TextStyle(fontSize: 16)),
        ),
      ),
    );
  }
}
