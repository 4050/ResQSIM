import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../engine/link_protocol.dart';
import '../engine/ventilator.dart';
import '../l10n/strings.dart';
import '../platform/platform.dart';
import '../link/code_pairing.dart';
import '../link/link_keeper.dart';
import '../link/link_transport.dart';
import '../link/remote_ventilator.dart';
import '../link_factories.dart';
import 'code_pairing_screen.dart';
import 'controls.dart';
import 'display_style.dart';
import 'sweep_trace.dart';
import 'tap_counter.dart';
import 'ventilator_controller.dart';

/// Ventilator role: the ventilator fills the screen and the instructor's
/// lung panel is hidden. A triple tap in the top-right corner opens it.
class VentilatorHome extends StatefulWidget {
  const VentilatorHome({
    super.key,
    this.initialCode,
    this.browser,
    this.clock,
    this.onChangeRole,
    this.link = const LinkFactories(),
  });

  /// Pairing with the instructor tablet.
  final LinkFactories link;

  final String? initialCode;
  final Browser? browser;

  /// Time source for the hidden-panel tap detection; tests pass a fake.
  final Duration Function()? clock;
  final VoidCallback? onChangeRole;

  static const cornerSize = 88.0;

  @override
  State<VentilatorHome> createState() => _VentilatorHomeState();
}

class _VentilatorHomeState extends State<VentilatorHome> {
  final _controller = VentilatorController();
  final _taps = TapCounter();
  final _stopwatch = Stopwatch()..start();
  late final Duration Function() _now = widget.clock ?? () => _stopwatch.elapsed;
  bool _panelOpen = false;
  CodePairing? _pairing;
  bool _linkUnsupported = false;

  /// Link to the instructor tablet once paired; null when standalone.
  RemoteVentilator? _remote;
  LinkKeeper? _keeper;

  bool _fromInvitation = false;
  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null) {
      _fromInvitation = true;
      _pairing = widget.link.deviceFlow(LinkRole.ventilator);
      _linkUnsupported = _pairing == null;
    } else if (widget.link.stationOnLaunch) {
      _pairing = widget.link.instructorFlow(LinkRole.ventilator, reverse: true);
    }
  }

  @override
  void dispose() {
    _pairing?.dispose();
    _disposeRemote();
    _controller.dispose();
    super.dispose();
  }

  void _disposeRemote() {
    _keeper?.dispose();
    _keeper = null;
    final r = _remote;
    _remote = null;
    if (r != null) {
      r.transport.close();
      r.dispose();
    }
  }

  void _startPairing({bool station = false}) {
    _fromInvitation = false;
    _pairing?.dispose();
    final flow = station
        ? widget.link.instructorFlow(LinkRole.ventilator, reverse: true)
        : widget.link.deviceFlow(LinkRole.ventilator);
    setState(() {
      _pairing = flow;
      _linkUnsupported = flow == null;
    });
  }

  void _stopPairing({bool closeConnection = true}) {
    final flow = _pairing;
    if (flow == null) return;
    if (closeConnection) flow.connector.close();
    flow.dispose();
    setState(() => _pairing = null);
  }

  void _linked(LinkTransport transport) {
    final code = _pairing?.code;
    _stopPairing(closeConnection: false);
    _disposeRemote();
    final remote = RemoteVentilator(_controller, transport);
    setState(() {
      _remote = remote;
      _keeper = code == null
          ? null
          : (LinkKeeper(
              code: code,
              isInstructor: false,
              newPairing: () => widget.link.deviceFlow(LinkRole.ventilator),
              onLinked: (t) {
                final old = remote.transport;
                remote.attach(t);
                old.close();
              },
            )..watch(transport));
      _panelOpen = false;
    });
  }

  void _disconnect() => setState(_disposeRemote);

  String _remoteStatus(RemoteVentilator remote) {
    if (remote.versionMismatch) return strings.versionMismatch;
    final name = strings.deviceName(LinkRole.instructor);
    if (remote.isConnected) return '$name: ${strings.linkConnected}';
    final k = _keeper;
    if (k != null && k.reconnecting) return '$name: ${strings.reconnecting}';
    if (k?.lastProblem case final p?) return '$name: ${strings.reconnectFailed(pairingProblemText(p))}';
    return '$name: ${strings.linkLost}';
  }

  /// Link part of the hidden panel: Connect when standalone; status,
  /// Reconnect and Disconnect when linked.
  Widget _linkSection() {
    final remote = _remote;
    if (remote == null) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            _linkUnsupported ? strings.pairingUnsupported : strings.deviceName(LinkRole.instructor),
            style: const TextStyle(fontSize: 14),
          ),
          AppButton(strings.showQr, () => _startPairing(station: true), minWidth: 70),
          AppButton(strings.connect, _startPairing, key: const Key('connectToInstructor'), minWidth: 80),
        ],
      );
    }
    final keeper = _keeper;
    return ListenableBuilder(
      listenable: Listenable.merge([remote, ?keeper]),
      builder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.controlledByInstructor,
            key: const Key('controlledByInstructor'),
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(
            _remoteStatus(remote),
            key: const Key('remoteStatus'),
            style: TextStyle(color: remote.isConnected && !remote.versionMismatch ? ecgColor : simColor),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (!remote.isConnected && keeper != null)
                Expanded(
                  child: keeper.reconnecting
                      ? AppButton(strings.cancel, keeper.cancel, key: const Key('cancelReconnect'), minWidth: 0)
                      : AppButton(
                          strings.reconnect,
                          keeper.reconnect,
                          key: const Key('reconnect'),
                          selected: true,
                          minWidth: 0,
                        ),
                ),
              Expanded(child: AppButton(strings.disconnect, _disconnect, key: const Key('disconnect'), minWidth: 0)),
            ],
          ),
        ],
      ),
    );
  }

  void _cornerTap() {
    if (_taps.tap(_now())) setState(() => _panelOpen = true);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: VentilatorScreen(controller: _controller, browser: widget.browser),
        ),
        Positioned(
          top: 0,
          right: 0,
          width: VentilatorHome.cornerSize,
          height: VentilatorHome.cornerSize,
          child: GestureDetector(
            key: const Key('panelCorner'),
            behavior: HitTestBehavior.translucent,
            onTap: _cornerTap,
          ),
        ),
        if (_panelOpen)
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: 520,
            child: SafeArea(
              child: LungPanel(
                key: const Key('lungPanel'),
                controller: _controller,
                linked: _remote != null,
                link: _linkSection(),
                onClose: () => setState(() => _panelOpen = false),
                onChangeRole: widget.onChangeRole,
              ),
            ),
          ),
        if (_pairing != null)
          Positioned.fill(
            child: CodePairingScreen(
              key: ObjectKey(_pairing),
              pairing: _pairing!,
              onLegacy: () {
                _stopPairing();
                _startPairing();
              },
              initialCode: _fromInvitation ? widget.initialCode : null,
              onConnected: _linked,
              onCancel: _stopPairing,
              onRetry: () {
                final station = _pairing!.reverse;
                _stopPairing();
                _startPairing(station: station);
              },
            ),
          ),
      ],
    );
  }
}

/// What the students see: pressure, flow and volume curves, measured values
/// and the settings bar.
class VentilatorScreen extends StatefulWidget {
  const VentilatorScreen({super.key, required this.controller, this.browser});

  final VentilatorController controller;
  final Browser? browser;

  @override
  State<VentilatorScreen> createState() => _VentilatorScreenState();
}

class _VentilatorScreenState extends State<VentilatorScreen> with SingleTickerProviderStateMixin {
  late final Browser _browser = widget.browser ?? Browser();
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  VentilatorController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    var dt = elapsed - _last;
    _last = elapsed;
    // Don't catch up on seconds after the tab was hidden.
    if (dt > const Duration(milliseconds: 100)) dt = const Duration(milliseconds: 100);
    _c.advance(dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transport = DisplayStyle.of(context)?.transport ?? false;
    return ColoredBox(
      color: transport ? const Color(0xFF061724) : bgColor,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) => Column(
            children: [
              if (transport) ColoredBox(color: const Color(0xFF17415B), child: _topBar()) else _topBar(),
              Expanded(
                child: Stack(
                  children: [
                    if (transport)
                      _transportCharts()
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
                    if (_c.paused) const _PausedBanner(),
                  ],
                ),
              ),
              _settingsBar(transport),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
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
          const Spacer(),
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

  Widget _settingsBar(bool transport) {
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
          for (final s in settings) Expanded(child: _settingTile(s, transport)),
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

  Widget _settingTile(VentSetting s, bool transport) {
    final value = _c.draft[s];
    final changed = value != _c.active[s] || _c.draft.mode != _c.active.mode;
    if (transport) {
      final tint = changed ? simColor : accentColor;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(strings.ventSettingName(s), style: const TextStyle(fontSize: 15)),
          ),
          Container(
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
        border: Border.all(color: changed ? accentColor : borderColor, width: changed ? 2 : 1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(strings.ventSettingName(s), style: const TextStyle(color: dimColor, fontSize: 14)),
          Text(
            formatSetting(s, value),
            key: Key('vent.setting.${s.name}'),
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: changed ? accentColor : null),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppButton(
                '−',
                value > s.min ? () => _c.editSetting(s, -1) : null,
                key: Key('vent.minus.${s.name}'),
                minWidth: 52,
              ),
              AppButton(
                '+',
                value < s.max ? () => _c.editSetting(s, 1) : null,
                key: Key('vent.plus.${s.name}'),
                minWidth: 52,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Hidden instructor panel on the ventilator: lung compliance and
/// resistance, pause and a new session. Lung changes take effect at once.
class LungPanel extends StatelessWidget {
  const LungPanel({
    super.key,
    required this.controller,
    this.onClose,
    this.onChangeRole,
    this.link,
    this.linked = false,
  });

  final VentilatorController controller;

  /// Connect to / linked with the instructor tablet.
  final Widget? link;

  /// The instructor tablet sets the lung, pause and new session; the local
  /// controls are hidden.
  final bool linked;
  final VoidCallback? onClose;
  final VoidCallback? onChangeRole;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Container(
        color: panelColor,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    strings.ventInstructorTitle,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  formatClock(c.elapsed),
                  key: const Key('vent.clock'),
                  style: TextStyle(fontSize: 20, color: c.paused ? simColor : dimColor),
                ),
                const SizedBox(width: 12),
                const Spacer(),
                if (onClose != null) AppButton(strings.close, onClose, minWidth: 90),
              ],
            ),
            const SizedBox(height: 12),
            if (link != null) ...[link!, const SizedBox(height: 12)],
            if (linked)
              Text(
                strings.lungFromInstructor(
                  c.lung.compliance.round(),
                  c.lung.resistance.round(),
                  c.lung.timeConstant.toStringAsFixed(2),
                ),
                key: const Key('lung.fromInstructor'),
                style: const TextStyle(color: dimColor, fontSize: 14),
              )
            else ...[
              LungControls(lung: c.lung, onChanged: c.setLung),
              const SizedBox(height: 4),
              Text(
                strings.timeConstant(c.lung.timeConstant.toStringAsFixed(2)),
                key: const Key('lung.timeConstant'),
                style: const TextStyle(color: dimColor, fontSize: 14),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      c.paused ? strings.resume : strings.pause,
                      c.togglePause,
                      key: const Key('vent.pause'),
                      selected: c.paused,
                      minWidth: 0,
                    ),
                  ),
                  Expanded(child: AppButton(strings.resetSession, c.reset, key: const Key('vent.reset'), minWidth: 0)),
                ],
              ),
            ],
            if (onChangeRole != null) AppButton(strings.changeRole, onChangeRole, key: const Key('vent.changeRole')),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

/// Compliance and resistance with - / slider / + each. Used on the
/// ventilator's own panel and, for a linked ventilator, on the instructor
/// tablet.
class LungControls extends StatelessWidget {
  const LungControls({super.key, required this.lung, required this.onChanged, this.compact = false});

  final Lung lung;
  final void Function(LungParam param, double value) onChanged;

  /// One row per parameter with the name in front (instructor tablet).
  final bool compact;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final p in LungParam.values) _row(p)]);

  Widget _row(LungParam p) {
    final value = lung[p];
    final controls = Row(
      children: [
        if (compact) SizedBox(width: 140, child: Text(strings.lungParamName(p), style: const TextStyle(fontSize: 14))),
        AppButton('−', () => onChanged(p, value - p.step), key: Key('lung.minus.${p.name}'), minWidth: 44),
        Expanded(
          child: ValueSlider(value: value, min: p.min, max: p.max, onChanged: (x) => onChanged(p, x)),
        ),
        AppButton('+', () => onChanged(p, value + p.step), key: Key('lung.plus.${p.name}'), minWidth: 44),
        SizedBox(
          width: 48,
          child: Text(
            '${value.round()}',
            key: Key('lung.${p.name}'),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
    if (compact) return controls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(strings.lungParamName(p), style: const TextStyle(fontSize: 14)),
        controls,
      ],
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
        child: Text(
          strings.paused,
          style: const TextStyle(color: simColor, fontSize: 48, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
