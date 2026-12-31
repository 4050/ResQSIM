import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:resqsim_waveforms/resqsim_waveforms.dart';

import '../../engine/monitor_audio.dart';
import '../../engine/patient.dart';
import '../../l10n/strings.dart';
import '../../platform/platform.dart';
import '../../state/monitor_feed.dart';
import '../../state/patient_source.dart';
import '../ui/controls.dart';
import '../ui/display_style.dart';
import '../ui/paused_banner.dart';
import '../ui/selected_builder.dart';
import '../ui/simulation_frames.dart';
import '../ui/sweep_trace.dart';
import 'cuff.dart';

/// Patient monitor: ECG, pleth and CO2 traces plus HR, SpO2, NIBP, RR and
/// EtCO2 numbers. Values come from [controller]; while the session is
/// paused the traces stop and "PAUSED" is shown.
class MonitorScreen extends StatefulWidget {
  const MonitorScreen({
    super.key,
    required this.controller,
    required this.feed,
    this.browser,
    this.badge,
    this.onTrace,
    this.embedded = false,
    this.focus = false,
  });
  final ValueChanged<Vital>? onTrace;
  final bool embedded, focus;

  /// Small status shown next to the simulation label (e.g. link state).
  final Widget? badge;

  final PatientSource controller;

  /// Waveform buffers; the instructor's mirror paints the same ones.
  final MonitorFeed feed;

  /// Browser features (sound, wake lock). Defaults to the platform bridge.
  final Browser? browser;

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> with SingleTickerProviderStateMixin {
  late final Browser _browser = widget.browser ?? Browser();
  final _fps = ValueNotifier<int>(0);
  final _beat = ValueNotifier<bool>(false);

  late final SimulationFrames _driver;
  int _frames = 0;
  Duration _fpsWindowStart = Duration.zero;
  Timer? _statusTimer;
  Timer? _beatTimer;

  final _cuff = Cuff();
  final _audio = MonitorAudio();
  int _remaining = 0;
  bool _settings = false;
  bool _review = false;
  int? _session;
  final _snapshots = <SweepBuffer, SweepBuffer>{};
  final _samples = <({Duration at, VitalSigns values, Set<Color> missing})>[];
  SweepBuffer _trace(SweepBuffer live) => _snapshots[live] ?? live;

  void _thaw() {
    for (final snapshot in _snapshots.values) {
      snapshot.dispose();
    }
    _snapshots.clear();
  }

  bool _cuffPlaying = false;

  void _startCuff() {
    setState(() => _cuff.start(_c.elapsed));
    _syncCuff();
  }

  void _stopCuff() {
    if (!_cuffPlaying) return;
    _cuffPlaying = false;
    _browser.stopCuff();
  }

  void _syncCuff() {
    final offset = _cuff.position(_c.elapsed);
    if (offset == null || !_driver.audible || !_browser.soundEnabled || _c.paused) {
      _stopCuff();
    } else if (!_cuffPlaying) {
      _cuffPlaying = true;
      _browser.playCuff(offset);
    }
  }

  void _clearReview() {
    _stopCuff();
    _cuff.reset();
    _samples.clear();
    _review = false;
    _thaw();
  }

  void _toggleFreeze() => setState(() {
    if (_snapshots.isNotEmpty) {
      _thaw();
      return;
    }
    _settings = false;
    _review = false;
    for (final buffer in [widget.feed.ecg, widget.feed.pleth, widget.feed.co2]) {
      _snapshots[buffer] = buffer.snapshot();
    }
  });

  int _lowHr = 50, _highHr = 140, _lowSat = 90;

  bool _alarm(Color channel) {
    if (_off.contains(channel)) return false;
    final v = _c.vitals;
    if (channel == ecgColor) return v[Vital.heartRate].round() < _lowHr || v[Vital.heartRate].round() > _highHr;
    return channel == plethColor && v[Vital.spo2].round() < _lowSat;
  }

  Widget _limit(String name, int value, int min, int max, ValueChanged<int> update) => Row(
    children: [
      Expanded(child: Text(name)),
      AppButton('−', value > min ? () => setState(() => update(value - 1)) : null, minWidth: 52),
      SizedBox(width: 60, child: Text('$value', textAlign: TextAlign.center)),
      AppButton('+', value < max ? () => setState(() => update(value + 1)) : null, minWidth: 52),
    ],
  );
  final _localOff = <Color>{};
  final _remoteOff = <Color>{};
  Set<Color> get _off =>
      _localOff.isEmpty ? _remoteOff : {..._localOff, ..._remoteOff, if (_localOff.contains(co2Color)) respColor};

  void _syncSensors() {
    final faults = _c.faults;
    if (faults.isEmpty && _remoteOff.isEmpty) return;
    final next = <Color>{
      if (faults.contains(SignalFault.ecgOff)) ecgColor,
      if (faults.contains(SignalFault.plethOff)) plethColor,
      if (faults.contains(SignalFault.cuffOff)) nibpColor,
      if (faults.contains(SignalFault.capnoOff)) co2Color,
      if (faults.contains(SignalFault.capnoOff) || faults.contains(SignalFault.respirationOff)) respColor,
    };
    if (next.length == _remoteOff.length && next.containsAll(_remoteOff)) return;
    for (final (color, buffer) in [
      (ecgColor, widget.feed.ecg),
      (plethColor, widget.feed.pleth),
      (co2Color, widget.feed.co2),
    ]) {
      if (_remoteOff.contains(color) != next.contains(color)) {
        buffer.clear();
        _thaw();
      }
    }
    if (next.contains(nibpColor)) {
      _stopCuff();
      _cuff.disconnect();
    }
    setState(() {
      _remoteOff
        ..clear()
        ..addAll(next);
    });
  }

  @override
  void didUpdateWidget(MonitorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focus && !oldWidget.focus) {
      _thaw();
      _review = false;
      _settings = false;
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncRunState);
      _c.addListener(_syncRunState);
      _session = _c.session;
      _clearReview();
      _syncRunState();
    }
  }

  PatientSource get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _session = _c.session;
    widget.feed.onBeat = () {
      if (!_driver.audible || _off.contains(ecgColor)) return;
      _beat.value = true;
      _browser.beep(frequency: MonitorAudio.pitch(_off.contains(plethColor) ? null : _c.vitals[Vital.spo2]));
      _beatTimer?.cancel();
      _beatTimer = Timer(const Duration(milliseconds: 120), () => _beat.value = false);
    };
    _driver = SimulationFrames(this, _onTick, _idle);
    _c.addListener(_syncRunState);
    _syncRunState();
    // Offline status changes once the service worker takes control of the page.
    (bool, bool, bool, bool) readStatus() =>
        (_browser.offlineReady, _browser.standalone, _browser.wakeLockActive, _browser.soundEnabled);
    var status = readStatus();
    _statusTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_driver.visible) return;
      final next = readStatus();
      if (mounted && next != status) setState(() => status = next);
    });
  }

  void _idle() {
    _stopCuff();
    _beatTimer?.cancel();
    _beat.value = false;
    _audio.tick(_c.elapsed, Duration.zero, audible: false);
    _frames = 0;
    _fpsWindowStart = Duration.zero;
    _fps.value = 0;
  }

  void _syncRunState() {
    _driver.update(!_c.paused);
    if (_session != _c.session) {
      _session = _c.session;
      setState(_clearReview);
    }
    _syncSensors();
  }

  void _onTick(Duration elapsed, Duration delta) {
    _c.advance(delta);
    if (!_c.paused) {
      widget.feed.generate(delta, _c.vitals, capnoProfile: _c.capnoProfile, faults: _c.faults);
      if (_samples.isEmpty || _c.elapsed - _samples.first.at >= const Duration(seconds: 10)) {
        _samples.insert(0, (at: _c.elapsed, values: _c.vitals, missing: {..._off}));
        if (_samples.length > 180) _samples.removeLast();
      }
      if (!_remoteOff.contains(nibpColor) && _cuff.update(_c.elapsed, _c.vitals)) setState(() {});
    }

    final now = _c.elapsed;
    _syncCuff();
    final tone = _audio.tick(
      now,
      elapsed,
      audible: _driver.audible && _browser.soundEnabled && !_c.paused && (_alarm(ecgColor) || _alarm(plethColor)),
    );
    if (tone != null) _browser.beep(frequency: tone, seconds: .14, volume: .18);
    final remaining = _audio.remaining(now);
    if (remaining != _remaining) setState(() => _remaining = remaining);
    _frames++;
    if (elapsed - _fpsWindowStart >= const Duration(seconds: 1)) {
      _fps.value = _frames;
      _frames = 0;
      _fpsWindowStart = elapsed;
    }
  }

  @override
  void dispose() {
    _c.removeListener(_syncRunState);
    _stopCuff();
    _driver.dispose();
    _statusTimer?.cancel();
    _beatTimer?.cancel();
    _beat.dispose();
    _fps.dispose();
    _thaw();
    widget.feed.onBeat = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DisplayStyle.of(context);
    final transport = style?.transport ?? false;
    final native = style?.monitorMode == "native";
    final pulse = native || (style?.pulse ?? false) || (widget.embedded && !transport);
    return ColoredBox(
      color: native ? canvasColor : bgColor,
      child: SafeArea(
        child: Column(
          children: [
            if (pulse && !widget.embedded)
              ColoredBox(
                color: panelColor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      const Text('ResQSim', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                      Text(
                        native ? '  PATIENT MONITOR' : '  PULSE',
                        style: const TextStyle(
                          letterSpacing: 2,
                          color: accentColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Text(strings.simulationLabel, style: const TextStyle(color: simColor, fontSize: 14)),
                        ),
                      ),
                      if (widget.badge != null)
                        Flexible(
                          child: FittedBox(fit: BoxFit.scaleDown, child: widget.badge!),
                        ),
                    ],
                  ),
                ),
              )
            else if (transport) ...[
              if (!widget.embedded) ColoredBox(color: const Color(0xFF263239), child: _topBar()),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 164),
                  child: SelectedBuilder(source: _c, select: () => _c.vitals, builder: (_, _) => _transportVitals()),
                ),
              ),
            ] else if (!widget.embedded)
              _topBar(),
            Expanded(
              flex: 4,
              child: Stack(
                children: [
                  if (native)
                    _nativeDisplay()
                  else if (pulse)
                    _pulseDisplay()
                  else if (transport)
                    Column(
                      children: [
                        for (final (buffer, label, color) in [
                          (_trace(widget.feed.ecg), widget.feed.lead.label, ecgColor),
                          (_trace(widget.feed.pleth), strings.pleth, plethColor),
                          (_trace(widget.feed.co2), strings.co2Trace, co2Color),
                        ])
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(6, 4, 10, 6),
                              decoration: const BoxDecoration(
                                border: Border(bottom: BorderSide(color: borderColor)),
                              ),
                              child: _interactiveTrace(
                                color,
                                _off.contains(color)
                                    ? Center(
                                        child: Text('$label · ${strings.sensorOff}', style: TextStyle(color: color)),
                                      )
                                    : SweepTrace(buffer: buffer, label: label, color: color),
                              ),
                            ),
                          ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(
                                child: _off.contains(ecgColor)
                                    ? Center(
                                        child: Text(
                                          '${strings.ecgLead} · ${strings.sensorOff}',
                                          style: TextStyle(color: ecgColor),
                                        ),
                                      )
                                    : SweepTrace(
                                        buffer: _trace(widget.feed.ecg),
                                        color: ecgColor,
                                        label: strings.ecgLead,
                                      ),
                              ),
                              Expanded(
                                child: _off.contains(plethColor)
                                    ? Center(
                                        child: Text(
                                          '${strings.pleth} · ${strings.sensorOff}',
                                          style: TextStyle(color: plethColor),
                                        ),
                                      )
                                    : SweepTrace(
                                        buffer: _trace(widget.feed.pleth),
                                        color: plethColor,
                                        label: strings.pleth,
                                      ),
                              ),
                              Expanded(
                                child: _off.contains(co2Color)
                                    ? Center(
                                        child: Text(
                                          '${strings.co2Trace} · ${strings.sensorOff}',
                                          style: TextStyle(color: co2Color),
                                        ),
                                      )
                                    : SweepTrace(
                                        buffer: _trace(widget.feed.co2),
                                        color: co2Color,
                                        label: strings.co2Trace,
                                      ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 260,
                          child: SelectedBuilder(source: _c, select: () => _c.vitals, builder: (_, _) => _numbers()),
                        ),
                      ],
                    ),
                  if (_review) Positioned.fill(child: _history()),
                  if (!widget.focus && (transport || pulse) && _settings) Positioned.fill(child: _sensorPanel()),
                  SelectedBuilder(
                    source: _c,
                    select: () => _c.paused,
                    builder: (_, _) => _c.paused ? const PausedBanner() : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            if (!widget.focus &&
                (!widget.embedded ||
                    MediaQuery.orientationOf(context) == Orientation.landscape ||
                    _review ||
                    _snapshots.isNotEmpty))
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      _snapshots.isEmpty ? strings.freeze : strings.unfreeze,
                      _toggleFreeze,
                      key: const Key('freeze'),
                      selected: _snapshots.isNotEmpty,
                      minWidth: 0,
                    ),
                  ),
                  Expanded(
                    child: AppButton(
                      strings.trends,
                      () => setState(() {
                        _review = !_review;
                        _settings = false;
                      }),
                      key: const Key('trends'),
                      selected: _review,
                      minWidth: 0,
                    ),
                  ),
                  Expanded(
                    child: SelectedBuilder(
                      source: _c,
                      select: () => _c.faults.isNotEmpty,
                      builder: (_, _) {
                        final bad = _c.faults.isNotEmpty || _off.isNotEmpty;
                        return Center(
                          child: Text(
                            _snapshots.isNotEmpty
                                ? strings.frozen
                                : bad
                                ? _off.isNotEmpty
                                      ? strings.probeMissing
                                      : strings.signalPoor
                                : strings.signalGood,
                            style: TextStyle(color: bad || _snapshots.isNotEmpty ? simColor : ecgColor, fontSize: 13),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            if (widget.focus)
              _browser.soundEnabled ? _muteButton() : const SizedBox.shrink()
            else if (pulse)
              ColoredBox(color: canvasColor, child: _controls())
            else if (transport)
              ColoredBox(color: const Color(0xFF263239), child: _controls())
            else
              _controls(),
          ],
        ),
      ),
    );
  }

  Widget _nativeDisplay() {
    Widget reading(String name, Color channel, String Function() value, {String? detail}) => SelectedBuilder(
      source: _c,
      select: () => _off.contains(channel) ? strings.noValue : value(),
      builder: (_, displayed) {
        final off = _off.contains(channel);
        final alarm = _alarm(channel);
        final color = off
            ? dimColor
            : alarm
            ? respColor
            : channel;
        return SignalCard(
          key: Key('native.$name'),
          tint: channel,
          alarm: alarm,
          child: Padding(
            padding: EdgeInsets.all(widget.embedded ? 4 : 10),
            child: LayoutBuilder(
              builder: (_, box) {
                final narrow = box.maxWidth < 230 || box.maxHeight < 90;
                final label = FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    off
                        ? '$name · ${strings.sensorOff}'
                        : alarm
                        ? '! $name'
                        : name,
                    style: TextStyle(color: color, fontSize: narrow ? 15 : 22, fontWeight: FontWeight.w700),
                  ),
                );
                final number = Expanded(
                  child: FittedBox(
                    alignment: Alignment.centerRight,
                    child: Text(
                      displayed,
                      style: TextStyle(color: color, fontSize: 100, height: 1.05, fontWeight: FontWeight.w700),
                    ),
                  ),
                );
                final caption = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label,
                    if (!narrow && !off && detail != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(detail, style: const TextStyle(fontSize: 14, color: dimColor)),
                      ),
                    if (!narrow && !off && channel == ecgColor)
                      ValueListenableBuilder<bool>(
                        valueListenable: _beat,
                        builder: (_, on, _) => Container(
                          margin: const EdgeInsets.only(top: 6),
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: on ? color : const Color(0x00000000),
                          ),
                        ),
                      ),
                  ],
                );
                return narrow
                    ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [caption, number])
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: box.maxWidth * (channel == nibpColor ? .22 : .36),
                            child: Align(alignment: Alignment.topLeft, child: caption),
                          ),
                          number,
                        ],
                      );
              },
            ),
          ),
        );
      },
    );
    return Column(
      key: const Key('native.monitor'),
      children: [
        for (final (buffer, trace, color, vital, name, limits) in [
          (
            widget.feed.ecg,
            widget.feed.lead.label,
            ecgColor,
            Vital.heartRate,
            strings.heartRate,
            'bpm · $_lowHr–$_highHr',
          ),
          (widget.feed.pleth, strings.pleth, plethColor, Vital.spo2, strings.spo2, '>= $_lowSat'),
          (widget.feed.co2, strings.co2Trace, co2Color, Vital.etco2, strings.etco2, null),
        ])
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 68,
                  child: SignalCard(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: _interactiveTrace(
                        color,
                        _off.contains(color)
                            ? Center(
                                child: Text('$trace · ${strings.sensorOff}', style: const TextStyle(color: dimColor)),
                              )
                            : SweepTrace(buffer: _trace(buffer), label: trace, color: color),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 32,
                  child: reading(name, color, () => _c.vitals[vital].round().toString(), detail: limits),
                ),
              ],
            ),
          ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 68,
                child: reading(
                  strings.nibp,
                  nibpColor,
                  () => _cuff.busy
                      ? strings.measuring
                      : _cuff.reading ??
                            (widget.embedded
                                ? '${_c.vitals[Vital.systolic].round()}/${_c.vitals[Vital.diastolic].round()}'
                                : strings.noValue),
                  detail: _cuff.measuredAt == null ? null : _stamp(_cuff.measuredAt!),
                ),
              ),
              Expanded(
                flex: 32,
                child: reading(
                  strings.respRate,
                  respColor,
                  () => _c.vitals[Vital.respRate].round().toString(),
                  detail: '/min',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _interactiveTrace(Color color, Widget child) {
    final onTrace = widget.onTrace;
    if (onTrace == null || _review || _settings) return child;
    final vital = color == ecgColor
        ? Vital.heartRate
        : color == plethColor
        ? Vital.spo2
        : Vital.etco2;
    return Semantics(
      button: true,
      label: strings.vitalName(vital),
      child: GestureDetector(
        key: Key('trace.${vital.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onTrace(vital),
        child: child,
      ),
    );
  }

  Widget _pulseDisplay() {
    return Column(
      key: const Key('pulse.display'),
      children: [
        for (final (buffer, label, color, vital, name, limits) in [
          (
            _trace(widget.feed.ecg),
            widget.feed.lead.label,
            ecgColor,
            Vital.heartRate,
            strings.heartRate,
            '$_lowHr - $_highHr',
          ),
          (_trace(widget.feed.pleth), strings.pleth, plethColor, Vital.spo2, strings.spo2, '>= $_lowSat'),
          (_trace(widget.feed.co2), strings.co2Trace, co2Color, Vital.etco2, strings.etco2, ''),
        ])
          Expanded(
            flex: color == ecgColor ? 12 : 10,
            child: Container(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: borderColor)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 7,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                      child: _interactiveTrace(
                        color,
                        _off.contains(color)
                            ? Center(
                                child: Text('$label · ${strings.sensorOff}', style: TextStyle(color: color)),
                              )
                            : SweepTrace(buffer: buffer, label: label, color: color),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: SelectedBuilder(
                      source: _c,
                      select: () => _off.contains(color) ? null : _c.vitals[vital].round(),
                      builder: (_, _) {
                        final alarm = _alarm(color);
                        final off = _off.contains(color);
                        return Container(
                          decoration: BoxDecoration(
                            color: alarm ? const Color(0xFF801D30) : canvasColor,
                            border: Border(left: BorderSide(width: 3, color: off ? borderColor : color)),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _vital(
                                alarm ? '! $name' : name,
                                off ? strings.noValue : _c.vitals[vital].round().toString(),
                                alarm
                                    ? respColor
                                    : off
                                    ? dimColor
                                    : color,
                                channel: color,
                                heart: color == ecgColor && !off,
                              ),
                              if (limits.isNotEmpty && !off)
                                Positioned(
                                  top: 9,
                                  right: 8,
                                  child: Text(
                                    limits,
                                    style: TextStyle(fontSize: 12, color: alarm ? respColor : dimColor),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          flex: 7,
          child: ColoredBox(
            color: panelColor,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 7,
                  child: Row(
                    children: [
                      Expanded(
                        child: widget.embedded && !(DisplayStyle.of(context)?.pulse ?? false)
                            ? SelectedBuilder(
                                source: _c,
                                select: () => (_c.vitals[Vital.systolic].round(), _c.vitals[Vital.diastolic].round()),
                                builder: (_, _) => _vital(
                                  strings.nibp,
                                  '${_c.vitals[Vital.systolic].round()}/${_c.vitals[Vital.diastolic].round()}',
                                  nibpColor,
                                ),
                              )
                            : _vital(
                                strings.nibp,
                                _cuff.busy ? strings.measuring : (_cuff.reading ?? strings.noValue),
                                nibpColor,
                              ),
                      ),
                      if (_cuff.measuredAt != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 14),
                          child: Text(_stamp(_cuff.measuredAt!), style: const TextStyle(color: dimColor)),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Container(
                    decoration: const BoxDecoration(
                      border: Border(left: BorderSide(color: borderColor, width: 3)),
                    ),
                    child: SelectedBuilder(
                      source: _c,
                      select: () => _c.vitals[Vital.respRate].round(),
                      builder: (_, _) => _vital(
                        strings.respRate,
                        _off.contains(co2Color) ? strings.noValue : _c.vitals[Vital.respRate].round().toString(),
                        respColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _stamp(Duration t) =>
      '${t.inMinutes.toString().padLeft(2, "0")}:${t.inSeconds.remainder(60).toString().padLeft(2, "0")}';

  Widget _topBar() {
    final offline = _browser.offlineReady ? strings.offlineReady : strings.offlineNotReady;
    final mode = _browser.standalone ? strings.modePwa : strings.modeBrowser;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              strings.simulationLabel,
              style: const TextStyle(color: simColor, fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ),
          const SizedBox(width: 16),
          if (widget.badge != null) widget.badge!,
          ValueListenableBuilder<int>(
            valueListenable: _fps,
            builder: (_, fps, _) =>
                Text(strings.fps(fps), style: TextStyle(color: fps >= 55 ? ecgColor : simColor, fontSize: 14)),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              '$mode · $offline',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: const TextStyle(color: dimColor, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _transportVitals() {
    final v = _c.vitals;
    String r(Vital x) => v[x].round().toString();
    return Row(
      key: const Key('transport.vitals'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, value, color, flex) in [
          (strings.heartRate, r(Vital.heartRate), ecgColor, 3),
          (strings.spo2, r(Vital.spo2), plethColor, 3),
          (strings.nibp, _cuff.busy ? strings.measuring : (_cuff.reading ?? strings.noValue), nibpColor, 5),
          (strings.etco2, r(Vital.etco2), co2Color, 3),
          (strings.respRate, r(Vital.respRate), respColor, 2),
        ])
          Expanded(
            flex: flex,
            child: Container(
              margin: const EdgeInsets.fromLTRB(2, 4, 2, 2),
              decoration: BoxDecoration(
                color: _alarm(color) ? const Color(0xFF721C22) : const Color(0xFF0C1215),
                border: Border(top: BorderSide(color: color, width: 3)),
              ),
              child: _vital(
                _alarm(color) ? '! $label' : label,
                _off.contains(color == respColor ? co2Color : color) ? strings.noValue : value,
                color,
                heart: color == ecgColor,
              ),
            ),
          ),
      ],
    );
  }

  Widget _numbers() {
    final v = _c.vitals;
    String r(Vital x) => v[x].round().toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: ColoredBox(
            color: _alarm(ecgColor) ? const Color(0xFF721C22) : bgColor,
            child: _vital(
              _alarm(ecgColor) ? '! ${strings.heartRate}' : strings.heartRate,
              r(Vital.heartRate),
              ecgColor,
              heart: true,
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: ColoredBox(
            color: _alarm(plethColor) ? const Color(0xFF721C22) : bgColor,
            child: _vital(_alarm(plethColor) ? '! ${strings.spo2}' : strings.spo2, r(Vital.spo2), plethColor),
          ),
        ),
        Expanded(flex: 2, child: _vital(strings.nibp, '${r(Vital.systolic)}/${r(Vital.diastolic)}', nibpColor)),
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

  Widget _vital(String name, String value, Color color, {bool heart = false, Color? channel}) {
    if (_off.contains(channel ?? color)) {
      value = strings.noValue;
      heart = false;
      name = '$name · ${strings.sensorOff}';
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: widget.embedded ? 2 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: TextStyle(color: color, fontSize: 14),
                ),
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
                    decoration: BoxDecoration(shape: BoxShape.circle, color: on ? color : const Color(0x00000000)),
                  ),
                ),
            ],
          ),
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 96),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sensorPanel() => ColoredBox(
    color: panelColor,
    child: SingleChildScrollView(
      child: Column(
        children: [
          Row(
            children: [
              for (final (label, color, buffer) in [
                (strings.ecgSensor, ecgColor, widget.feed.ecg),
                (strings.spo2, plethColor, widget.feed.pleth),
                (strings.etco2, co2Color, widget.feed.co2),
              ])
                Expanded(
                  child: AppButton(
                    label,
                    _remoteOff.contains(color)
                        ? null
                        : () => setState(() {
                            if (!_localOff.remove(color)) {
                              _localOff.add(color);
                            } else {
                              buffer.clear();
                            }
                          }),
                    selected: !_off.contains(color),
                    key: Key('sensor.$label'),
                    minWidth: 0,
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(child: Text(strings.leadSelect)),
              for (final lead in LimbLead.values)
                Expanded(
                  child: AppButton(
                    lead.label,
                    () => setState(() => widget.feed.lead = lead),
                    key: Key('lead.${lead.name}'),
                    selected: lead == widget.feed.lead,
                    minWidth: 0,
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(child: Text(strings.sweep)),
              for (final seconds in [3, 6, 12])
                Expanded(
                  child: AppButton(
                    strings.duration(Duration(seconds: seconds)),
                    () => setState(() => widget.feed.setSweep(seconds)),
                    key: Key('sweep.$seconds'),
                    selected: widget.feed.ecg.length == widget.feed.sampleRate * seconds,
                    minWidth: 0,
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(child: Text(strings.gain)),
              for (final gain in [.5, 1.0, 2.0])
                Expanded(
                  child: AppButton(
                    '$gain×',
                    () => setState(() {
                      widget.feed.ecgGain = gain;
                      widget.feed.ecg.clear();
                    }),
                    selected: widget.feed.ecgGain == gain,
                    minWidth: 0,
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(child: Text(strings.nibpAuto)),
              for (final minutes in [0, 1, 3, 5])
                Expanded(
                  child: AppButton(
                    minutes == 0 ? strings.manualBp : strings.duration(Duration(minutes: minutes)),
                    () => setState(() => _cuff.minutes = minutes),
                    selected: _cuff.minutes == minutes,
                    minWidth: 0,
                  ),
                ),
            ],
          ),
          _limit(strings.lowHr, _lowHr, 0, _highHr - 1, (value) => _lowHr = value),
          _limit(strings.highHr, _highHr, _lowHr + 1, 250, (value) => _highHr = value),
          _limit(strings.lowSat, _lowSat, 50, 100, (value) => _lowSat = value),
        ],
      ),
    ),
  );

  Widget _history() => ColoredBox(
    color: canvasColor,
    child: ListenableBuilder(
      listenable: _c,
      builder: (_, _) => Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              children: [
                Text(strings.trends, style: const TextStyle(color: accentColor, fontSize: 18)),
                Row(
                  children: [
                    for (final label in ['min:s', strings.heartRate, strings.spo2, strings.respRate, strings.etco2])
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label, style: const TextStyle(color: dimColor)),
                        ),
                      ),
                  ],
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: _samples.length,
                    itemBuilder: (_, i) {
                      final sample = _samples[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(child: Center(child: Text(_stamp(sample.at)))),
                            for (final (v, color) in [
                              (Vital.heartRate, ecgColor),
                              (Vital.spo2, plethColor),
                              (Vital.respRate, respColor),
                              (Vital.etco2, co2Color),
                            ])
                              Expanded(
                                child: Center(
                                  child: Text(
                                    sample.missing.contains(color)
                                        ? strings.noValue
                                        : sample.values[v].round().toString(),
                                    style: TextStyle(color: color),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Column(
              children: [
                Text(strings.historyBp, style: const TextStyle(color: nibpColor, fontSize: 18)),
                if (_cuff.history.isEmpty) Text(strings.noReadings, style: const TextStyle(color: dimColor)),
                Expanded(
                  child: ListView(
                    children: [
                      for (final r in _cuff.history)
                        Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(
                            '${_stamp(r.at)}    ${r.value}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: nibpColor),
                          ),
                        ),
                    ],
                  ),
                ),
                if ((DisplayStyle.of(context)?.monitorMode ?? 'classic') == 'classic')
                  AppButton(
                    _cuff.busy ? strings.measuring : strings.measureBp,
                    _remoteOff.contains(nibpColor) || _cuff.busy ? null : _startCuff,
                    minWidth: 0,
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _muteButton() => AppButton(
    _remaining > 0 ? '${strings.resumeAlarms} ${_stamp(Duration(seconds: _remaining))}' : strings.muteAlarms,
    () => setState(() {
      _audio.toggle(_c.elapsed);
      _remaining = _audio.remaining(_c.elapsed);
    }),
    key: const Key('muteAlarms'),
    selected: _remaining > 0,
    minWidth: 0,
  );

  Widget _controls() {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if ((DisplayStyle.of(context)?.monitorMode ?? 'classic') != 'classic') ...[
            Expanded(
              child: AppButton(
                widget.embedded ? strings.localDisplay : strings.sensors,
                () => setState(() {
                  _review = false;
                  _thaw();
                  _settings = !_settings;
                }),
                key: Key(widget.embedded ? 'monitor.display' : 'sensors'),
                selected: _settings,
                minWidth: 0,
              ),
            ),
            Expanded(
              child: AppButton(
                _cuff.busy ? strings.measuring : strings.measureBp,
                _remoteOff.contains(nibpColor) || _cuff.busy ? null : _startCuff,
                key: const Key('measureBp'),
                minWidth: 0,
              ),
            ),
          ],
          if (_browser.soundEnabled) Flexible(child: _muteButton()),
          Flexible(
            child: AppButton(_browser.soundEnabled ? strings.soundOn : strings.soundOff, () {
              setState(() => _browser.soundEnabled ? _browser.disableSound() : _browser.enableSound());
              _syncCuff();
            }, minWidth: 0),
          ),
          Flexible(
            child: AppButton(_browser.wakeLockActive ? strings.screenKeptOn : strings.keepScreenOn, () async {
              final ok = await _browser.requestWakeLock();
              if (mounted) setState(() {});
              if (!ok) debugPrint('Wake Lock unavailable');
            }, minWidth: 0),
          ),
        ],
      ),
    );
  }
}
