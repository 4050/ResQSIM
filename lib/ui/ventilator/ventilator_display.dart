import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../engine/vent_alarms.dart';
import '../../engine/vent_audio.dart';
import '../../engine/ventilator.dart';
import '../../l10n/strings.dart';
import '../../platform/platform.dart';
import '../../state/ventilator_controller.dart';
import '../core/controls.dart';
import '../core/display_style.dart';
import '../core/paused_banner.dart';
import '../core/sweep_trace.dart';
import 'vent_loops.dart';

/// What the students see: pressure, flow and volume curves, measured values
/// and the settings bar.
class VentilatorScreen extends StatefulWidget {
  const VentilatorScreen({super.key, required this.controller, this.browser, this.connection});
  final Widget? connection;

  final VentilatorController controller;
  final Browser? browser;

  @override
  State<VentilatorScreen> createState() => _VentilatorScreenState();
}

enum _Page { controls, monitoring, loops, alarms, modes }

class _VentilatorScreenState extends State<VentilatorScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Browser _browser = widget.browser ?? Browser();
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  _Page _page = _Page.controls;
  bool _stopRequested = false;
  final _audio = VentAudio();
  bool _breaths = true;
  bool _foreground = true;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _browser.stopAirflow();
      _audio.tick(Duration.zero, null);
    }
  }

  double _drag = 0;
  String _label(VentAlarm alarm) => switch (alarm) {
    VentAlarm.highPressure => strings.highPeak,
    VentAlarm.lowPressure => strings.lowPeak,
    VentAlarm.highVolume => strings.highVte,
    VentAlarm.lowVolume => strings.lowVte,
    VentAlarm.highMinute => strings.highMinute,
    VentAlarm.lowMinute => strings.lowMinute,
    VentAlarm.apnea => strings.ventApnea,
    VentAlarm.disconnect => strings.openCircuit,
    VentAlarm.leak => strings.circuitLeak,
  };
  VentilatorController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    var dt = elapsed - _last;
    _last = elapsed;
    // Don't catch up on seconds after the tab was hidden.
    if (dt > const Duration(milliseconds: 100)) dt = const Duration(milliseconds: 100);
    _c.advance(dt);
    final playing = _foreground && _browser.soundEnabled && !_c.paused && !_c.standby;
    final tone = playing && _c.muteSeconds == 0 ? VentTone.select(_c.alarms.active) : null;
    final note = _audio.tick(elapsed, tone);
    if (note != null) _browser.beep(frequency: note, seconds: .12, volume: .12);
    if (playing && _breaths) {
      _browser.airflow(_c.ventilator.currentFlow);
    } else {
      _browser.stopAirflow();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _browser.stopAirflow();
    if (widget.browser == null) _browser.disableSound();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transport = DisplayStyle.of(context)?.ventTransport ?? false;
    final native = DisplayStyle.of(context)?.ventMode == 'native';
    return ColoredBox(
      color: transport
          ? const Color(0xFF061724)
          : native
          ? canvasColor
          : bgColor,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) => Column(
            children: [
              if (transport) ColoredBox(color: const Color(0xFF17415B), child: _topBar()) else _topBar(),
              if (!native) _toolbar(),
              if (_page == _Page.controls && !_c.standby && !_stopRequested) _holds(),
              if (_c.alarms.active.isNotEmpty)
                Container(
                  color: const Color(0xFF982D24),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(6),
                  child: Text(
                    _c.alarms.active.map(_label).join('   ·   '),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (transport || _page != _Page.controls || _stopRequested || _c.standby)
                      _pageBody()
                    else if (native)
                      _nativeCharts()
                    else
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Expanded(
                                  child: SweepTrace(
                                    buffer: _c.pressure,
                                    color: pressureColor,
                                    label: strings.pressureTrace,
                                  ),
                                ),
                                Expanded(
                                  child: SweepTrace(buffer: _c.flow, color: flowColor, label: strings.flowTrace),
                                ),
                                Expanded(
                                  child: SweepTrace(buffer: _c.volume, color: volumeColor, label: strings.volumeTrace),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: 250, child: _readings()),
                        ],
                      ),
                    if (_c.paused) const PausedBanner(),
                  ],
                ),
              ),
              _settingsBar(transport, native),
              if (native) _toolbar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _holds() {
    final engine = _c.ventilator;
    return Row(
      children: [
        Expanded(
          child: AppButton(
            strings.ventManual,
            engine.canTrigger ? _c.manualBreath : null,
            key: const Key('vent.manual'),
            minWidth: 0,
          ),
        ),
        Expanded(
          child: AppButton(
            _c.boostSeconds > 0 ? '${strings.ventBoost} · ${_c.boostSeconds}s' : strings.ventBoost,
            _c.paused ? null : _c.toggleBoost,
            selected: _c.boostSeconds > 0,
            key: const Key('vent.boost'),
            minWidth: 0,
          ),
        ),
        if (_browser.soundEnabled)
          Expanded(
            child: AppButton(
              _breaths ? 'Airflow: on' : 'Airflow: off',
              () => setState(() => _breaths = !_breaths),
              key: const Key('vent.airflow'),
              selected: _breaths,
              minWidth: 0,
            ),
          ),
        for (final phase in BreathHold.values)
          Expanded(
            child: AppButton(
              phase == BreathHold.inspiration ? strings.inspHold : strings.expHold,
              _c.paused || _c.lung.leak > 0 || engine.holding && engine.requested != phase
                  ? null
                  : () => _c.hold(phase),
              key: Key('hold.${phase.name}'),
              selected: engine.requested == phase,
              minWidth: 0,
            ),
          ),
        if (engine.requested != null)
          Expanded(
            child: Text(
              engine.holding && engine.holdPressure != null
                  ? '${strings.holdActive} · ${engine.holdPressure!.toStringAsFixed(1)} cmH2O'
                  : strings.holdPending,
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _toolbar() => Row(
    children: [
      for (final (page, title) in [
        (_Page.controls, strings.ventControls),
        (_Page.monitoring, strings.ventMonitoring),
        (_Page.loops, strings.ventLoops),
        (_Page.alarms, strings.ventAlarms),
        (_Page.modes, strings.ventModes),
      ])
        Expanded(
          child: AppButton(
            title,
            () => setState(() {
              _page = page;
              _stopRequested = false;
            }),
            selected: _page == page,
            key: Key('vent.page.${page.name}'),
            minWidth: 0,
          ),
        ),
      Expanded(
        child: AppButton(
          strings.standby,
          () => setState(() {
            _stopRequested = !_c.standby && !_stopRequested;
            _page = _Page.controls;
          }),
          key: const Key('vent.standby'),
          selected: _c.standby || _stopRequested,
          minWidth: 0,
        ),
      ),
    ],
  );

  Widget _pageBody() {
    if (_stopRequested && !_c.standby) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(strings.stopVent, style: const TextStyle(fontSize: 24)),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppButton(strings.cancel, () => setState(() => _stopRequested = false)),
                AppButton(strings.confirm, () {
                  _c.setStandby(true);
                  setState(() => _stopRequested = false);
                }, key: const Key('vent.stopConfirm')),
              ],
            ),
          ],
        ),
      );
    }
    if (_c.standby && _page != _Page.alarms && _page != _Page.modes) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(strings.standby, style: const TextStyle(fontSize: 32, color: simColor)),
            AppButton(
              strings.startVent,
              _c.hasDraft
                  ? null
                  : () {
                      _c.setStandby(false);
                      setState(() {
                        _page = _Page.controls;
                        _stopRequested = false;
                      });
                    },
              key: const Key('vent.start'),
              primary: true,
            ),
          ],
        ),
      );
    }
    return switch (_page) {
      _Page.controls => _transportCharts(),
      _Page.loops => Column(
        children: [
          AppButton(
            _c.reference.isEmpty ? strings.ventSave : strings.ventClear,
            _c.lastLoop.isEmpty && _c.reference.isEmpty ? null : _c.toggleReference,
            key: const Key('vent.reference'),
          ),
          Expanded(child: VentLoops(_c.lastLoop, reference: _c.reference)),
        ],
      ),
      _Page.monitoring => GridView.count(
        crossAxisCount: 3,
        childAspectRatio: 2.3,
        padding: const EdgeInsets.all(12),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          for (final r in VentReading.values)
            ColoredBox(
              color: panelColor,
              child: Column(
                children: [
                  Text(strings.ventReadingName(r), style: const TextStyle(color: dimColor)),
                  Expanded(
                    child: FittedBox(
                      child: Text(
                        _readingText(r, _c.measurements),
                        key: Key('vent.reading.${r.name}'),
                        style: TextStyle(color: _readingColor(r), fontWeight: FontWeight.w700, fontSize: 42),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      _Page.alarms => ListView(
        children: [
          for (final entry in _c.alarms.limits.entries) _limitRow(entry.key, entry.value),
          if (_c.alarms.active.isEmpty) Text(strings.noAlarms, textAlign: TextAlign.center),
          Text(strings.ventHistory, style: const TextStyle(color: accentColor, fontSize: 18)),
          for (final event in _c.alarms.history)
            Text(
              '${event.at.inMinutes}:${(event.at.inSeconds % 60).toString().padLeft(2, "0")}  ${event.active ? "+" : "−"}  ${_label(event.alarm)}',
              style: TextStyle(color: event.active ? simColor : dimColor),
            ),
        ],
      ),
      _Page.modes => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${strings.ventActive} · ${strings.ventModeName(_c.active.mode)}',
              style: const TextStyle(fontSize: 24),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final m in VentMode.values)
                  AppButton(
                    strings.ventModeName(m),
                    () => _c.editMode(m),
                    selected: _c.draft.mode == m,
                    key: Key('mode.pick.${m.name}'),
                  ),
              ],
            ),
            if (_c.hasDraft)
              Text(
                '${strings.ventDraft} · ${strings.ventModeName(_c.draft.mode)}',
                style: const TextStyle(color: simColor),
              ),
          ],
        ),
      ),
    };
  }

  Widget _limitRow(VentAlarm alarm, int value) {
    final id = switch (alarm) {
      VentAlarm.highPressure => 'true',
      VentAlarm.lowVolume => 'false',
      _ => alarm.name,
    };
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(child: SizedBox(width: 200, child: Text(_label(alarm)))),
        AppButton('−', () => _c.adjustAlarm(alarm, -1), key: Key('limit.minus.$id'), minWidth: 62),
        SizedBox(
          width: 96,
          child: Text(
            '$value',
            key: Key('limit.$id'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24),
          ),
        ),
        AppButton('+', () => _c.adjustAlarm(alarm, 1), key: Key('limit.plus.$id'), minWidth: 62),
      ],
    );
  }

  Widget _topBar() {
    final native = DisplayStyle.of(context)?.ventMode == 'native';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          if (native)
            Flexible(
              flex: 2,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'ResQSim  ·  ${strings.roleVentilator.toUpperCase()}   ',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          Flexible(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                strings.simulationLabel,
                style: const TextStyle(color: simColor, fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Text(
            strings.ventModeName(_c.active.mode),
            key: const Key('vent.activeMode'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          if (native && widget.connection != null)
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(fit: BoxFit.scaleDown, child: widget.connection),
              ),
            )
          else
            const Spacer(),
          if (_c.boostSeconds > 0 && _page != _Page.controls)
            Flexible(
              child: Text('${strings.ventBoost} · ${_c.boostSeconds}s', style: const TextStyle(color: simColor)),
            ),
          Flexible(
            child: AppButton(
              _browser.soundEnabled ? strings.soundOn : strings.soundOff,
              () => setState(() => _browser.soundEnabled ? _browser.disableSound() : _browser.enableSound()),
              key: const Key("vent.sound"),
              minWidth: 0,
            ),
          ),
          if (_browser.soundEnabled)
            Flexible(
              child: AppButton(
                _c.muteSeconds > 0 ? '${strings.resumeAlarms} ${_c.muteSeconds}s' : strings.muteAlarms,
                _c.toggleMute,
                selected: _c.muteSeconds > 0,
                minWidth: 0,
              ),
            ),
          AppButton(_browser.wakeLockActive ? strings.screenKeptOn : strings.keepScreenOn, () async {
            await _browser.requestWakeLock();
            if (mounted) setState(() {});
          }),
          // Room for the hidden corner.
          const SizedBox(width: 80),
        ],
      ),
    );
  }

  Widget _readings() {
    final m = _c.measurements;
    return Column(
      children: [
        for (final r in VentReading.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(strings.ventReadingName(r), style: const TextStyle(color: dimColor, fontSize: 14)),
                    ),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _readingText(r, m),
                        key: Key('vent.reading.${r.name}'),
                        style: TextStyle(color: _readingColor(r), fontSize: 30, fontWeight: FontWeight.w700),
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

  String _readingText(VentReading r, BreathMeasurements? m) {
    final v = r.valueFrom(m, _c.active);
    if (v == null) return strings.noValue;
    return strings.ventReadingValue(r, v.toStringAsFixed(r.decimals));
  }

  Color _readingColor(VentReading r) => switch (r) {
    VentReading.peakPressure ||
    VentReading.plateauPressure ||
    VentReading.meanPressure ||
    VentReading.peep => pressureColor,
    VentReading.exhaledVolume || VentReading.minuteVolume => volumeColor,
    _ => const Color(0xFFFFFFFF),
  };

  Widget _nativeCharts() {
    Widget metric(VentReading r, Color color, {bool small = false}) {
      final name = Text(
        strings.ventReadingName(r),
        style: TextStyle(fontSize: small ? 14 : 18, color: respColor, fontWeight: FontWeight.w600),
      );
      final value = Text(
        _readingText(r, _c.measurements),
        key: Key('vent.reading.${r.name}'),
        style: TextStyle(fontSize: small ? 18 : 64, height: 1.05, color: color, fontWeight: FontWeight.w700),
      );
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: small
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(children: [name, const SizedBox(width: 8), value]),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      flex: 1,
                      child: FittedBox(fit: BoxFit.scaleDown, child: name),
                    ),
                    Expanded(flex: 3, child: FittedBox(child: value)),
                  ],
                ),
        ),
      );
    }

    return Column(
      key: const Key('native.ventilator'),
      children: [
        for (final (buffer, label, color, interval, left, right) in [
          (_c.pressure, strings.pressureTrace, pressureColor, 10.0, VentReading.peakPressure, VentReading.peep),
          (_c.flow, strings.flowTrace, flowColor, 45.0, VentReading.minuteVolume, VentReading.rate),
          (_c.volume, strings.volumeTrace, volumeColor, 300.0, VentReading.exhaledVolume, VentReading.ieRatio),
        ])
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 68,
                  child: SignalCard(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(40, 10, 10, 10),
                      child: CustomPaint(
                        painter: ChartGrid(buffer.min, buffer.max, interval),
                        child: SweepTrace(buffer: buffer, label: label, color: color),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 32,
                  child: SignalCard(
                    tint: color,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          metric(left, color),
                          Container(width: 1, color: color.withValues(alpha: .4)),
                          metric(right, color),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: 32,
          child: Row(
            children: [
              metric(VentReading.plateauPressure, pressureColor, small: true),
              metric(VentReading.meanPressure, pressureColor, small: true),
              metric(VentReading.fio2, respColor, small: true),
            ],
          ),
        ),
      ],
    );
  }

  Widget _transportCharts() => Row(
    key: const Key('transport.charts'),
    children: [
      SizedBox(
        width: (MediaQuery.sizeOf(context).width * .21).clamp(168, 254).toDouble(),
        child: ColoredBox(color: const Color(0xFF0F2A3B), child: _readings()),
      ),
      Expanded(
        child: Column(
          children: [
            for (final (buffer, label, color, interval) in [
              (_c.pressure, strings.pressureTrace, pressureColor, 10.0),
              (_c.flow, strings.flowTrace, flowColor, 45.0),
              (_c.volume, strings.volumeTrace, volumeColor, 300.0),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(38, 10, 14, 10),
                  child: CustomPaint(
                    painter: ChartGrid(buffer.min, buffer.max, interval),
                    child: SweepTrace(buffer: buffer, label: label, color: color),
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _settingsBar(bool transport, bool native) {
    final settings = [
      for (final s in VentSetting.values)
        if (s.usedIn(_c.draft.mode)) s,
    ];
    return Container(
      color: transport ? const Color(0xFF183B51) : panelColor,
      padding: const EdgeInsets.all(8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in VentMode.values)
                AppButton(
                  strings.ventModeName(mode),
                  () => _c.editMode(mode),
                  key: Key('vent.mode.${mode.name}'),
                  selected: _c.draft.mode == mode,
                ),
            ],
          ),
          for (final s in settings) Expanded(child: _settingTile(s, transport, native)),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton(
                strings.confirm,
                _c.hasDraft ? _c.confirm : null,
                key: const Key('vent.confirm'),
                selected: _c.hasDraft,
              ),
              AppButton(strings.cancel, _c.hasDraft ? _c.discardDraft : null, key: const Key('vent.cancel')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _settingTile(VentSetting s, bool transport, bool native) {
    final value = _c.draft[s];
    final changed = value != _c.ventilator.settings[s] || _c.draft.mode != _c.active.mode;
    if (transport) {
      final tint = changed ? simColor : accentColor;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(strings.ventSettingName(s), style: const TextStyle(fontSize: 15)),
          ),
          GestureDetector(
            key: Key('dial.${s.name}'),
            onVerticalDragStart: (_) => _drag = 0,
            onVerticalDragUpdate: (event) {
              _drag -= event.delta.dy * (event.delta.dy.abs() > 12 ? 2 : 1);
              final steps = (_drag / 8).truncate();
              if (steps != 0) {
                _drag -= steps * 8;
                _c.editSetting(s, steps);
              }
            },
            child: Container(
              height: 66,
              width: 66,
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: canvasColor,
                border: Border.all(color: tint, width: 3),
              ),
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                child: Text(
                  formatSetting(s, value),
                  key: Key('vent.setting.${s.name}'),
                  style: TextStyle(color: tint, fontWeight: FontWeight.w700, fontSize: 26),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final delta in [-1, 1])
                Expanded(
                  child: AppButton(
                    delta < 0 ? '−' : '+',
                    (delta < 0 ? value > s.min : value < s.max) ? () => _c.editSetting(s, delta) : null,
                    key: Key('vent.${delta < 0 ? "minus" : "plus"}.${s.name}'),
                    minWidth: 0,
                  ),
                ),
            ],
          ),
        ],
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: native ? canvasColor : null,
        border: Border.all(color: changed ? accentColor : borderColor, width: changed ? 2 : 1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              strings.ventSettingName(s),
              style: TextStyle(color: native ? respColor : dimColor, fontSize: native ? 16 : 14),
            ),
          ),
          if (native)
            Container(
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              color: changed ? simColor : accentColor,
            ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatSetting(s, value),
              key: Key('vent.setting.${s.name}'),
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: changed ? accentColor : null),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: AppButton(
                  '−',
                  value > s.min ? () => _c.editSetting(s, -1) : null,
                  key: Key('vent.minus.${s.name}'),
                  minWidth: 0,
                ),
              ),
              Expanded(
                child: AppButton(
                  '+',
                  value < s.max ? () => _c.editSetting(s, 1) : null,
                  key: Key('vent.plus.${s.name}'),
                  minWidth: 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
