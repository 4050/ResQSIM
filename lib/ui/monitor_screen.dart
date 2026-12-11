import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../engine/capnography.dart';
import '../engine/patient.dart';
import '../engine/waveforms.dart';
import '../l10n/strings.dart';
import '../platform/platform.dart';
import 'controls.dart';
import 'patient_controller.dart';
import 'sweep_trace.dart';

/// Patient monitor: ECG, pleth and CO2 traces plus HR, SpO2, NIBP, RR and
/// EtCO2 numbers. Values come from [controller]; while the session is
/// paused the traces stop and "PAUSED" is shown.
class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key, required this.controller, this.browser});

  final PatientController controller;

  /// Browser features (sound, wake lock). Defaults to the platform bridge.
  final Browser? browser;

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> with SingleTickerProviderStateMixin {
  static const _sampleRate = 250;
  static const _sweepSeconds = 6;

  final _gen = VitalsGenerator(sampleRate: _sampleRate);
  final _capno = CapnoGenerator(sampleRate: _sampleRate);
  final _ecg = SweepBuffer(length: _sampleRate * _sweepSeconds, min: -0.6, max: 1.3);
  final _pleth = SweepBuffer(length: _sampleRate * _sweepSeconds, min: -0.1, max: 1.4);
  // CO2 trace scale: 0..60 mmHg; higher values are drawn at the top edge.
  final _co2 = SweepBuffer(length: _sampleRate * _sweepSeconds, min: -2, max: 60);
  late final Browser _browser = widget.browser ?? Browser();
  final _fps = ValueNotifier<int>(0);
  final _beat = ValueNotifier<bool>(false);

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _carry = 0;
  int _frames = 0;
  Duration _fpsWindowStart = Duration.zero;
  Timer? _statusTimer;

  PatientController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _syncGenerators();
    _gen.onBeat = () {
      _beat.value = true;
      _browser.beep();
      Future.delayed(const Duration(milliseconds: 120), () => _beat.value = false);
    };
    _ticker = createTicker(_onTick)..start();
    // Offline status changes once the service worker takes control of the page.
    _statusTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) setState(() {});
    });
  }

  void _syncGenerators() {
    final v = _c.vitals;
    _gen.heartRate = v[Vital.heartRate];
    _capno.respRate = v[Vital.respRate];
    _capno.etco2 = v[Vital.etco2];
  }

  void _onTick(Duration elapsed) {
    var dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (dt > 0.1) dt = 0.1; // don't catch up on seconds after the tab was hidden

    _c.advance(Duration(microseconds: (dt * 1e6).round()));
    if (!_c.paused) {
      _syncGenerators();
      _carry += dt * _sampleRate;
      final count = _carry.floor();
      _carry -= count;
      _gen.generate(count, (e, p) {
        _ecg.push(e);
        _pleth.push(p);
      });
      _capno.generate(count, _co2.push);
      _ecg.commit();
      _pleth.commit();
      _co2.commit();
    }

    _frames++;
    if (elapsed - _fpsWindowStart >= const Duration(seconds: 1)) {
      _fps.value = _frames;
      _frames = 0;
      _fpsWindowStart = elapsed;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _statusTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: bgColor,
      child: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: Stack(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            Expanded(child: SweepTrace(buffer: _ecg, color: ecgColor, label: strings.ecgLead)),
                            Expanded(child: SweepTrace(buffer: _pleth, color: plethColor, label: strings.pleth)),
                            Expanded(child: SweepTrace(buffer: _co2, color: co2Color, label: strings.co2Trace)),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 260,
                        child: ListenableBuilder(listenable: _c, builder: (_, _) => _numbers()),
                      ),
                    ],
                  ),
                  ListenableBuilder(
                    listenable: _c,
                    builder: (_, _) => _c.paused ? const _PausedBanner() : const SizedBox.shrink(),
                  ),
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
              style: const TextStyle(color: simColor, fontWeight: FontWeight.w700, fontSize: 16)),
          const Spacer(),
          ValueListenableBuilder<int>(
            valueListenable: _fps,
            builder: (_, fps, _) => Text(strings.fps(fps),
                style: TextStyle(color: fps >= 55 ? ecgColor : simColor, fontSize: 14)),
          ),
          const SizedBox(width: 16),
          Text('$mode · $offline', style: const TextStyle(color: dimColor, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _numbers() {
    final v = _c.vitals;
    String r(Vital x) => v[x].round().toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: _vital(strings.heartRate, r(Vital.heartRate), ecgColor, heart: true)),
        Expanded(flex: 3, child: _vital(strings.spo2, r(Vital.spo2), plethColor)),
        Expanded(
          flex: 2,
          child: _vital(strings.nibp, '${r(Vital.systolic)}/${r(Vital.diastolic)}', nibpColor),
        ),
        Expanded(
          flex: 2,
          child: Row(
            children: [
              Expanded(child: _vital(strings.etco2, r(Vital.etco2), co2Color)),
              Expanded(child: _vital(strings.respRate, r(Vital.respRate), respColor)),
            ],
          ),
        ),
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
            Flexible(
              child: Text(name,
                  maxLines: 1, softWrap: false, overflow: TextOverflow.fade,
                  style: TextStyle(color: color, fontSize: 14)),
            ),
            if (heart)
              ValueListenableBuilder<bool>(
                valueListenable: _beat,
                // Pulse indicator is drawn, not a glyph: a heart symbol is missing
                // from the bundled font, and Flutter would fetch an emoji font online.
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
          const Spacer(),
          AppButton(_browser.soundEnabled ? strings.soundOn : strings.soundOff, () {
            setState(() => _browser.soundEnabled ? _browser.disableSound() : _browser.enableSound());
          }),
          AppButton(_browser.wakeLockActive ? strings.screenKeptOn : strings.keepScreenOn, () async {
            final ok = await _browser.requestWakeLock();
            if (mounted) setState(() {});
            if (!ok) debugPrint('Wake Lock unavailable');
          }),
        ],
      ),
    );
  }
}

class _PausedBanner extends StatelessWidget {
  const _PausedBanner();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xCC000000),
          border: Border.all(color: simColor, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(strings.paused,
            style: const TextStyle(color: simColor, fontSize: 48, fontWeight: FontWeight.w700)),
      ),
    );
  }
}
