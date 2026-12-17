import 'package:flutter/widgets.dart';

import '../engine/patient.dart';
import '../engine/session_log.dart';
import '../l10n/strings.dart';
import 'controls.dart';
import 'monitor_feed.dart';
import 'patient_controller.dart';
import 'sweep_trace.dart';

/// Transition times the instructor can pick.
const transitionChoices = [
  Duration.zero,
  Duration(seconds: 5),
  Duration(seconds: 10),
  Duration(seconds: 15),
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 2),
];

/// Hidden instructor panel shown over the monitor in one-iPad mode.
///
/// The instructor moves sliders to new target values, picks a transition
/// time and taps "Apply"; the monitor then moves smoothly to the targets.
/// Also: pause/resume, new session, timestamped notes and the session log.
class InstructorPanel extends StatefulWidget {
  const InstructorPanel({
    super.key,
    required this.controller,
    required this.feed,
    this.onClose,
    this.onChangeRole,
    this.showMirror = true,
    this.devices,
    this.monitor,
    this.linkSummary,
    this.ventSummary,
    this.ventilation,
  });

  final PatientController controller;

  /// The students' waveforms, mirrored at the top of the panel.
  final MonitorFeed feed;

  /// Hides the panel; null when the panel is always shown.
  final VoidCallback? onClose;

  /// Returns to the role choice; null hides the button.
  final VoidCallback? onChangeRole;

  /// Whether to show the small copy of the monitor at the top. Not needed
  /// when the full monitor is already next to the panel.
  final bool showMirror;

  /// Linked devices and their Connect buttons, shown under the header.
  final Widget? devices;
  final Widget Function(bool focus)? monitor;
  final Widget? linkSummary, ventSummary, ventilation;

  @override
  State<InstructorPanel> createState() => _InstructorPanelState();
}

enum _Page { patient, ventilator, scenario, devices, timeline }

class _InstructorPanelState extends State<InstructorPanel> {
  final Map<Vital, double> _pending = {};
  bool _presets = false;
  bool _focus = false, _left = false;
  _Page _page = _Page.patient;
  double _dragValue = 0;
  Vital? _editing;
  String _digits = '';
  Duration _over = const Duration(seconds: 30);

  /// Session time when "Note" was pressed; null when no note is being typed.
  Duration? _noteAt;
  final _noteText = TextEditingController();
  final _noteFocus = FocusNode();

  PatientController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _resetPending();
  }

  @override
  void dispose() {
    _noteText.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  void _resetPending() {
    for (final v in Vital.values) {
      _pending[v] = _c.patient.targetOf(v).roundToDouble();
    }
  }

  bool _changed(Vital v) => _pending[v] != _c.patient.targetOf(v).roundToDouble();

  bool get _hasChanges => Vital.values.any(_changed);

  void _setPending(Vital vital, double value) {
    setState(() {
      _pending[vital] = vital.clamp(value);
      // Keep the pair consistent while editing.
      if (vital == Vital.diastolic && _pending[Vital.diastolic]! > _pending[Vital.systolic]!) {
        _pending[Vital.systolic] = _pending[Vital.diastolic]!;
      }
      if (vital == Vital.systolic && _pending[Vital.systolic]! < _pending[Vital.diastolic]!) {
        _pending[Vital.diastolic] = _pending[Vital.systolic]!;
      }
    });
  }

  void _undo() {
    _c.undoTargets(strings.undoLog);
    setState(_resetPending);
  }

  List<(String, String, VitalSigns)> get _states {
    final baseline = VitalSigns.initial();
    // Editable training examples, independent of the physiology engine.
    return [
      ('stable', strings.stable, baseline),
      (
        'deterioration',
        strings.deterioration,
        const VitalSigns({
          Vital.heartRate: 130,
          Vital.spo2: 85,
          Vital.systolic: 80,
          Vital.diastolic: 45,
          Vital.respRate: 32,
          Vital.etco2: 28,
        }),
      ),
      (
        'arrest',
        strings.arrest,
        const VitalSigns({
          Vital.heartRate: 0,
          Vital.spo2: 50,
          Vital.systolic: 0,
          Vital.diastolic: 0,
          Vital.respRate: 0,
          Vital.etco2: 0,
        }),
      ),
      (
        'rosc',
        strings.rosc,
        const VitalSigns({
          Vital.heartRate: 110,
          Vital.spo2: 94,
          Vital.systolic: 100,
          Vital.diastolic: 60,
          Vital.respRate: 16,
          Vital.etco2: 40,
        }),
      ),
    ];
  }

  void _stage(VitalSigns values) => setState(() {
    for (final v in Vital.values) {
      _pending[v] = values[v];
    }
    _presets = false;
    _editing = null;
    _page = _Page.patient;
  });

  Widget _quickPanel() {
    final states = _states;
    final options = [
      ('brady', strings.brady, <Vital, double>{Vital.heartRate: 40}),
      ('tachy', strings.tachy, <Vital, double>{Vital.heartRate: 150}),
      ('desat', strings.desat, <Vital, double>{Vital.spo2: 82}),
      ('lowBp', strings.lowBp, <Vital, double>{Vital.systolic: 80, Vital.diastolic: 45}),
      ('noResp', strings.noResp, <Vital, double>{Vital.respRate: 0, Vital.etco2: 0}),
    ];
    return SingleChildScrollView(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Text(strings.stageHint, style: const TextStyle(color: dimColor)),
          ),
          Text(strings.studentSensors, style: const TextStyle(color: dimColor)),
          Wrap(
            children: [
              for (final (sensor, label) in [
                (SignalFault.ecgOff, strings.ecgSensor),
                (SignalFault.plethOff, strings.spo2),
                (SignalFault.cuffOff, strings.nibp),
                (SignalFault.capnoOff, strings.etco2),
                (SignalFault.respirationOff, strings.respRate),
              ])
                Builder(
                  builder: (_) {
                    final blocked = sensor == SignalFault.respirationOff && _c.faults.contains(SignalFault.capnoOff);
                    final connected = !blocked && !_c.faults.contains(sensor);
                    return AppButton(
                      connected ? label : '$label · ${strings.sensorOff}',
                      blocked ? null : () => _c.toggleFault(sensor),
                      key: Key('student.${sensor.name}'),
                      selected: connected,
                      minWidth: 0,
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(strings.signalControls, style: const TextStyle(color: dimColor)),
          Wrap(
            children: [
              for (final (fault, label) in [
                (SignalFault.motion, strings.motion),
                (SignalFault.electrode, strings.electrode),
                (SignalFault.perfusion, strings.perfusion),
              ])
                AppButton(
                  label,
                  () => _c.toggleFault(fault),
                  key: Key('fault.${fault.name}'),
                  selected: _c.faults.contains(fault),
                  minWidth: 0,
                ),
            ],
          ),
          for (int i = 0; i < states.length; i += 2)
            Row(
              children: [
                for (final (id, label, values) in states.skip(i).take(2))
                  Expanded(
                    child: AppButton(label, () => _stage(values), key: Key('preset.$id'), selected: true, minWidth: 0),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          for (int i = 0; i < options.length; i += 2)
            Row(
              children: [
                for (final (id, label, values) in options.skip(i).take(2))
                  Expanded(
                    child: AppButton(
                      '$label\n${values.values.map((v) => v.round()).join("/")}',
                      () {
                        setState(() {
                          _pending.addAll(values);
                          _page = _Page.patient;
                          _presets = false;
                        });
                      },
                      key: Key('preset.$id'),
                      minWidth: 0,
                    ),
                  ),
              ],
            ),
          AppButton(
            strings.cancel,
            () => setState(() {
              _presets = false;
              _page = _Page.patient;
            }),
          ),
        ],
      ),
    );
  }

  Widget _keypad(Vital vital) {
    final value = double.tryParse(_digits);
    final valid = value != null && value >= vital.min && value <= vital.max;
    return SingleChildScrollView(
      child: Column(
        children: [
          Text(
            '${strings.vitalName(vital)}   ${vital.min.round()}–${vital.max.round()}',
            style: const TextStyle(color: dimColor),
          ),
          if (vital == Vital.heartRate)
            Row(
              children: [
                for (final (name, rate) in [(strings.brady, 40), (strings.tachy, 150)])
                  Expanded(
                    child: AppButton(
                      '$name · $rate',
                      () {
                        _setPending(vital, rate.toDouble());
                        setState(() => _editing = null);
                      },
                      key: Key('rate.$rate'),
                      minWidth: 0,
                    ),
                  ),
              ],
            ),
          Text(_digits.isEmpty ? '–' : _digits, style: TextStyle(fontSize: 32, color: valid ? accentColor : simColor)),
          for (int i = 1; i <= 7; i += 3) Row(children: [for (int j = i; j < i + 3; j++) _digit(j)]),
          Row(
            children: [
              Expanded(child: AppButton(strings.clearEntry, () => setState(() => _digits = ''), minWidth: 0)),
              _digit(0),
              Expanded(child: AppButton(strings.cancel, () => setState(() => _editing = null), minWidth: 0)),
            ],
          ),
          AppButton(
            strings.confirm,
            valid
                ? () {
                    _setPending(vital, value);
                    setState(() => _editing = null);
                  }
                : null,
            key: const Key('stageNumber'),
            primary: true,
          ),
        ],
      ),
    );
  }

  Widget _digit(int digit) => Expanded(
    child: AppButton(
      '$digit',
      _digits.length >= 3 ? null : () => setState(() => _digits += '$digit'),
      key: Key('digit.$digit'),
      minWidth: 0,
    ),
  );

  void _apply() {
    _c.applyTargets(Map.of(_pending), _over);
    setState(_resetPending);
  }

  void _startNote() {
    setState(() => _noteAt = _c.elapsed);
    _noteFocus.requestFocus();
  }

  void _finishNote({required bool save}) {
    if (save) _c.addNote(_noteText.text, _noteAt!);
    _noteText.clear();
    _noteFocus.unfocus();
    setState(() => _noteAt = null);
  }

  void _newSession() {
    _c.reset();
    setState(_resetPending);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.monitor != null) return _workspace();
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) => Container(
        decoration: const BoxDecoration(
          color: panelColor,
          border: Border(left: BorderSide(color: borderColor)),
        ),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            Expanded(
              child: _editing != null
                  ? _keypad(_editing!)
                  : _presets
                  ? _quickPanel()
                  : SingleChildScrollView(
                      key: const Key('instructorScroll'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.showMirror) ...[
                            MiniMonitor(controller: _c, feed: widget.feed),
                            const SizedBox(height: 8),
                          ],
                          if (widget.devices != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: canvasColor, borderRadius: BorderRadius.circular(14)),
                              child: widget.devices,
                            ),
                            const SizedBox(height: 12),
                          ],
                          Row(
                            children: [
                              SizedBox(
                                width: 122,
                                child: Text(
                                  strings.vitalsLabel,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                ),
                              ),
                              SizedBox(
                                width: 52,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    strings.currentValue,
                                    style: const TextStyle(color: dimColor, fontSize: 13),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              SizedBox(
                                width: 56,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    strings.targetValue,
                                    style: const TextStyle(color: dimColor, fontSize: 13),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          for (final v in Vital.values) _vitalRow(v),
                          const SizedBox(height: 6),

                          const SizedBox(height: 8),
                          Text(
                            strings.sessionLog,
                            style: const TextStyle(color: dimColor, fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(height: 140, child: _log()),
                        ],
                      ),
                    ),
            ),
            if (_editing != null || _presets)
              const SizedBox.shrink()
            else if (_noteAt == null) ...[
              if (_hasChanges) _preview(),
              _transitionRow(),
              _actions(),
              _sessionButtons(),
            ] else
              _noteEditor(),
          ],
        ),
      ),
    );
  }

  void _open(_Page page) => setState(() {
    _editing = null;
    _presets = false;
    _page = page;
  });

  Widget _workspace() => ColoredBox(
    color: canvasColor,
    child: SafeArea(
      child: LayoutBuilder(
        builder: (_, size) {
          final stacked = size.maxWidth < 940 && size.maxHeight > size.maxWidth;
          final compact = size.maxHeight < 550;
          final monitor = widget.monitor!(_focus);
          return ListenableBuilder(
            listenable: _c,
            builder: (_, _) {
              final deck =
                  _page == _Page.patient &&
                  !_presets &&
                  _editing == null &&
                  _noteAt == null &&
                  size.maxWidth >= 980 &&
                  size.maxHeight >= 640;
              return Column(
                children: [
                  ColoredBox(
                    color: panelColor,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Row(
                                children: [
                                  Text(
                                    strings.brand,
                                    style: const TextStyle(
                                      fontSize: 23,
                                      fontWeight: FontWeight.w700,
                                      color: accentColor,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    strings.instructorTitle.toUpperCase(),
                                    style: const TextStyle(letterSpacing: 1, fontWeight: FontWeight.w700, fontSize: 15),
                                  ),
                                  const SizedBox(width: 12),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                    decoration: BoxDecoration(color: simColor, borderRadius: BorderRadius.circular(6)),
                                    child: Text(
                                      strings.simulationLabel,
                                      style: const TextStyle(color: bgColor, fontWeight: FontWeight.w700, fontSize: 12),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Text(
                                    formatClock(_c.elapsed),
                                    key: const Key('clock'),
                                    style: TextStyle(
                                      fontSize: 23,
                                      color: _c.paused ? simColor : respColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (!_focus && widget.linkSummary != null)
                                    GestureDetector(onTap: () => _open(_Page.devices), child: widget.linkSummary),
                                ],
                              ),
                            ),
                          ),
                          AppButton(
                            _c.paused ? strings.resume : strings.pause,
                            _c.togglePause,
                            key: const Key('pause'),
                            selected: _c.paused,
                            minWidth: 0,
                          ),
                          AppButton(
                            _focus ? strings.exitFocus : strings.focus,
                            () => setState(() {
                              _focus = !_focus;
                              _page = _Page.patient;
                              _presets = false;
                            }),
                            key: const Key('focus'),
                            selected: _focus,
                            minWidth: 0,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Flex(
                      direction: stacked ? Axis.vertical : Axis.horizontal,
                      textDirection: !stacked && _left ? TextDirection.rtl : TextDirection.ltr,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: stacked
                              ? 35
                              : deck
                              ? 42
                              : 53,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: ClipRRect(borderRadius: BorderRadius.circular(12), child: monitor),
                                ),
                                if (_focus)
                                  Row(
                                    children: [
                                      for (final (id, label, value) in _states)
                                        Expanded(
                                          flex: id == 'deterioration' ? 3 : 2,
                                          child: AppButton(
                                            label,
                                            () => _stage(value),
                                            key: Key('focus.$id'),
                                            minWidth: 0,
                                          ),
                                        ),
                                    ],
                                  )
                                else if (!compact) ...[
                                  if (widget.ventSummary != null)
                                    Padding(padding: const EdgeInsets.all(6), child: widget.ventSummary),
                                  if (_page != _Page.timeline)
                                    SizedBox(height: 25, child: ClipRect(child: _lastEvent())),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          flex: stacked
                              ? 65
                              : deck
                              ? 58
                              : 47,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: deck ? _deck() : _pageContent()),
                                if (_noteAt != null)
                                  _noteEditor()
                                else if (!deck && _editing == null && !_presets && _page != _Page.scenario) ...[
                                  if (_hasChanges && !compact) _preview(),
                                  _transitionRow(),
                                  _actions(),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (deck) ...[
                    // Keep the scale under the finger when the first edit opens the summary.
                    SizedBox(
                      height: 56,
                      child: _hasChanges
                          ? _preview()
                          : Center(
                              child: Text(
                                '${strings.currentValue}  →  ${strings.targetValue}     ·     ${strings.duration(_over)}',
                                style: const TextStyle(color: dimColor, fontSize: 14),
                              ),
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Row(
                        children: [
                          Expanded(flex: 6, child: _transitionRow()),
                          const SizedBox(width: 12),
                          Expanded(flex: 5, child: _actions()),
                        ],
                      ),
                    ),
                  ],
                  if (!_focus)
                    ColoredBox(
                      color: panelColor,
                      child: Row(
                        children: [
                          for (final (page, name) in [
                            (_Page.patient, strings.patient),
                            (_Page.ventilator, strings.roleVentilator),
                            (_Page.scenario, strings.scenario),
                            (_Page.devices, strings.devicesTitle),
                            (_Page.timeline, strings.timeline),
                          ])
                            Expanded(
                              child: AppButton(
                                name,
                                () => _open(page),
                                key: Key('nav.${page.name}'),
                                minWidth: 0,
                                selected: _page == page,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    ),
  );

  Widget _lastEvent() {
    final latest = _c.patient.log.latest;
    return Text(
      latest == null ? strings.logEmpty : '${formatClock(latest.at)}    ${logText(latest)}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: dimColor, fontSize: 14),
    );
  }

  Widget _pageContent() {
    if (_editing != null) return _keypad(_editing!);
    if (_presets) return _quickPanel();
    switch (_page) {
      case _Page.scenario:
        return _quickPanel();
      case _Page.devices:
        return SingleChildScrollView(
          child: Column(
            children: [
              ?widget.devices,
              AppButton(
                strings.mirror,
                () => setState(() => _left = !_left),
                key: const Key('mirror'),
                selected: _left,
              ),
            ],
          ),
        );
      case _Page.ventilator:
        return SingleChildScrollView(
          child:
              widget.ventilation ??
              Column(
                children: [Text(strings.linkNotConnected), AppButton(strings.connect, () => _open(_Page.devices))],
              ),
        );
      case _Page.timeline:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(strings.sessionLog, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            Expanded(child: _log()),
            if (_noteAt == null) _sessionButtons(),
          ],
        );
      case _Page.patient:
        return SingleChildScrollView(
          key: const Key('instructorScroll'),
          child: Column(
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 128,
                    child: Text(strings.patient, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      strings.currentValue,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: dimColor, fontSize: 14),
                    ),
                  ),
                  const Spacer(),
                  Text(strings.targetValue, style: const TextStyle(color: dimColor, fontSize: 14)),
                  const SizedBox(width: 8),
                ],
              ),
              for (final v in Vital.values) _vitalRow(v),
              if (!_focus && _noteAt == null) _sessionButtons(),
            ],
          ),
        );
    }
  }

  Widget _actions() => Row(
    children: [
      Expanded(
        child: AppButton(
          strings.discardChanges,
          _hasChanges ? () => setState(_resetPending) : null,
          key: const Key('discard'),
          minWidth: 0,
        ),
      ),
      Expanded(
        child: AppButton(
          strings.undoTargets,
          _c.canUndo && !_hasChanges ? _undo : null,
          key: const Key('undo'),
          minWidth: 0,
        ),
      ),
      Expanded(
        flex: 2,
        child: AppButton(
          widget.monitor != null && _hasChanges
              ? '${strings.apply} (${Vital.values.where(_changed).length})'
              : strings.apply,
          _hasChanges ? _apply : null,
          key: const Key('apply'),
          primary: true,
          minWidth: 0,
        ),
      ),
    ],
  );

  Widget _header() {
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(strings.instructorTitle, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(width: 12),
                Text(
                  formatClock(_c.elapsed),
                  key: const Key('clock'),
                  style: TextStyle(fontSize: 20, color: _c.paused ? simColor : dimColor),
                ),
              ],
            ),
          ),
        ),
        AppButton(
          _c.paused ? strings.resume : strings.pause,
          _c.togglePause,
          key: const Key('pause'),
          selected: _c.paused,
          minWidth: 90,
        ),
        if (widget.onClose != null) AppButton(strings.close, widget.onClose, minWidth: 90),
      ],
    );
  }

  Widget _deck() => Column(
    key: const Key('instructorScroll'),
    children: [
      Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final v in [Vital.heartRate, Vital.spo2, Vital.systolic, Vital.diastolic, Vital.etco2, Vital.respRate])
              Expanded(child: _vitalRow(v, vertical: true)),
          ],
        ),
      ),
      if (!_focus) ...[const SizedBox(height: 6), _sessionButtons()],
    ],
  );

  Widget _vitalRow(Vital vital, {bool vertical = false}) {
    final progress = _c.patient.progressOf(vital);
    final current = _c.vitals[vital].round();
    final pending = _pending[vital]!;
    final changed = _changed(vital);
    final tint = switch (vital) {
      Vital.heartRate => ecgColor,
      Vital.spo2 => plethColor,
      Vital.systolic || Vital.diastolic => nibpColor,
      Vital.etco2 => co2Color,
      Vital.respRate => respColor,
    };
    final sensor = switch (vital) {
      Vital.heartRate => SignalFault.ecgOff,
      Vital.spo2 => SignalFault.plethOff,
      Vital.systolic || Vital.diastolic => SignalFault.cuffOff,
      Vital.etco2 => SignalFault.capnoOff,
      Vital.respRate => SignalFault.respirationOff,
    };
    final blocked = vital == Vital.respRate && _c.faults.contains(SignalFault.capnoOff);
    final connected = !blocked && !_c.faults.contains(sensor);
    final label = sensor == SignalFault.cuffOff ? strings.nibp : strings.vitalName(vital);
    final toggle = Semantics(
      label: blocked ? '$label · ${strings.etco2} · ${strings.sensorOff}' : label,
      toggled: connected,
      enabled: !blocked,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        key: Key('inline.${vital.name}'),
        onTap: blocked ? null : () => _c.toggleFault(sensor),
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 38,
              height: 23,
              alignment: connected ? Alignment.centerRight : Alignment.centerLeft,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: connected ? tint : canvasColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: connected
                      ? tint
                      : blocked
                      ? borderColor
                      : dimColor,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: connected
                      ? bgColor
                      : blocked
                      ? borderColor
                      : dimColor,
                ),
                child: const SizedBox.square(dimension: 15),
              ),
            ),
          ),
        ),
      ),
    );
    final editor = GestureDetector(
      key: Key('edit.${vital.name}'),
      onVerticalDragStart: (_) => _dragValue = pending,
      onVerticalDragUpdate: (d) {
        _dragValue = vital.clamp(_dragValue - d.delta.dy / 4);
        _setPending(vital, _dragValue.roundToDouble());
      },
      onTap: _noteAt != null
          ? null
          : () => setState(() {
              _editing = vital;
              _digits = '';
            }),
      child: Container(
        width: vertical ? double.infinity : 56,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: changed ? tint.withValues(alpha: .14) : canvasColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: changed ? tint : canvasColor),
        ),
        child: Text(
          '${pending.round()}',
          key: Key('pending.${vital.name}'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: changed ? tint : dimColor),
        ),
      ),
    );
    if (vertical) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.only(bottom: 3),
        decoration: BoxDecoration(
          color: panelColor,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: changed ? tint : borderColor),
        ),
        child: Column(
          children: [
            toggle,
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(strings.vitalName(vital), style: TextStyle(fontSize: 14, color: connected ? tint : dimColor)),
            ),
            Text(
              '$current',
              key: Key('current.${vital.name}'),
              style: TextStyle(fontSize: 29, fontWeight: FontWeight.w700, color: connected ? tint : dimColor),
            ),
            SizedBox(
              height: 18,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  !connected
                      ? (blocked ? 'EtCO2 ${strings.sensorOff}' : strings.sensorOff)
                      : progress == null
                      ? ''
                      : '→ ${_c.patient.targetOf(vital).round()} · ${strings.duration(Duration(seconds: (progress.remaining.inMilliseconds / 1000).ceil()))}',
                  key: Key('remaining.${vital.name}'),
                  style: const TextStyle(fontSize: 12, color: dimColor),
                ),
              ),
            ),
            Expanded(
              child: _VerticalScale(vital: vital, value: pending, color: tint, onChanged: (x) => _setPending(vital, x)),
            ),
            Text(strings.targetValue, style: const TextStyle(color: dimColor, fontSize: 12)),
            Padding(padding: const EdgeInsets.all(4), child: editor),
            Row(
              children: [
                for (final sign in [-1, 1])
                  Expanded(
                    child: AppButton(
                      sign < 0 ? '−' : '+',
                      () => _setPending(vital, _pending[vital]! + sign * vital.step),
                      key: Key('${sign < 0 ? "minus" : "plus"}.${vital.name}'),
                      minWidth: 0,
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    final row = Row(
      children: [
        toggle,
        SizedBox(
          width: 74,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.vitalName(vital),
                style: TextStyle(fontSize: 14, color: connected ? tint : dimColor, fontWeight: FontWeight.w600),
              ),
              if (!connected)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    blocked ? 'EtCO2 ${strings.sensorOff}' : strings.sensorOff,
                    style: const TextStyle(fontSize: 11, color: dimColor),
                  ),
                ),
              if (progress != null) ...[
                Text(
                  '→ ${_c.patient.targetOf(vital).round()} · ${strings.duration(Duration(seconds: (progress.remaining.inMicroseconds / 1000000).ceil()))}',
                  key: Key('remaining.${vital.name}'),
                  style: const TextStyle(fontSize: 12, color: dimColor),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  width: 70,
                  height: 3,
                  child: ColoredBox(
                    color: borderColor,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: progress.fraction,
                        child: ColoredBox(color: tint),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(
          width: 52,
          child: Text(
            '$current',
            key: Key('current.${vital.name}'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, color: tint, fontWeight: FontWeight.w700),
          ),
        ),
        AppButton(
          '−',
          () => _setPending(vital, _pending[vital]! - vital.step),
          key: Key('minus.${vital.name}'),
          minWidth: 44,
        ),
        Expanded(
          child: ValueSlider(
            color: tint,
            value: pending,
            min: vital.min,
            max: vital.max,
            onChanged: (x) => _setPending(vital, x),
          ),
        ),
        AppButton(
          '+',
          () => _setPending(vital, _pending[vital]! + vital.step),
          key: Key('plus.${vital.name}'),
          minWidth: 44,
        ),
        editor,
      ],
    );
    if (widget.monitor == null) return row;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: changed ? const Color(0xFF163049) : panelColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: changed ? accentColor : borderColor, width: 1.5),
      ),
      child: row,
    );
  }

  Widget _preview() {
    final changes = Vital.values.where(_changed).toList();
    return Container(
      key: const Key('changes.preview'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: canvasColor, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          Column(
            children: [
              Text('${strings.apply} (${changes.length})', style: const TextStyle(color: dimColor, fontSize: 12)),
              Text(
                strings.duration(_over),
                key: const Key('changes.duration'),
                style: const TextStyle(color: accentColor, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 84),
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    for (final v in changes)
                      Text(
                        '${strings.vitalName(v)}  ${_c.vitals[v].round()} → ${_pending[v]!.round()}',
                        key: Key('changes.${v.name}'),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _transitionRow() {
    return Row(
      children: [
        for (final d in transitionChoices)
          Expanded(
            child: AppButton(
              strings.duration(d),
              () => setState(() => _over = d),
              key: Key('over.${d.inSeconds}'),
              selected: d == _over,
              minWidth: 0,
            ),
          ),
      ],
    );
  }

  Widget _sessionButtons() {
    return Row(
      children: [
        Expanded(
          child: AppButton(
            strings.quickPresets,
            () => setState(() => _presets = true),
            key: const Key('presets'),
            minWidth: 0,
          ),
        ),
        Expanded(child: AppButton(strings.note, _startNote, key: const Key('note'), minWidth: 0)),
        Expanded(child: AppButton(strings.resetSession, _newSession, key: const Key('reset'), minWidth: 0)),
        if (widget.onChangeRole != null)
          Expanded(
            child: AppButton(strings.changeRole, widget.onChangeRole, key: const Key('changeRole'), minWidth: 0),
          ),
      ],
    );
  }

  Widget _noteEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(color: accentColor),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Text(formatClock(_noteAt!), style: const TextStyle(color: dimColor, fontSize: 16)),
              const SizedBox(width: 10),
              Expanded(
                child: Stack(
                  children: [
                    ListenableBuilder(
                      listenable: _noteText,
                      builder: (_, _) => _noteText.text.isEmpty
                          ? Text(strings.notePlaceholder, style: const TextStyle(color: dimColor, fontSize: 16))
                          : const SizedBox.shrink(),
                    ),
                    EditableText(
                      key: const Key('noteField'),
                      controller: _noteText,
                      focusNode: _noteFocus,
                      style: const TextStyle(fontSize: 16, color: Color(0xFFFFFFFF)),
                      cursorColor: accentColor,
                      backgroundCursorColor: dimColor,
                      onSubmitted: (_) => _finishNote(save: true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: AppButton(
                strings.saveNote,
                () => _finishNote(save: true),
                key: const Key('saveNote'),
                selected: true,
                minWidth: 0,
              ),
            ),
            Expanded(
              child: AppButton(
                strings.cancel,
                () => _finishNote(save: false),
                key: const Key('cancelNote'),
                minWidth: 0,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _log() {
    final entries = _c.patient.log.entries.reversed.toList();
    if (entries.isEmpty) {
      return Text(strings.logEmpty, style: const TextStyle(color: dimColor, fontSize: 14));
    }
    return ListView.builder(
      primary: false,
      itemCount: entries.length,
      itemBuilder: (_, i) {
        final e = entries[i];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text('${formatClock(e.at)}  ${logText(e)}', style: const TextStyle(fontSize: 14)),
        );
      },
    );
  }
}

/// Small copy of the students' monitor for the instructor: the same traces
/// and numbers, so the instructor sees what the students see while the
/// panel covers part of the screen.
class MiniMonitor extends StatelessWidget {
  const MiniMonitor({super.key, required this.controller, required this.feed});

  final PatientController controller;
  final MonitorFeed feed;

  @override
  Widget build(BuildContext context) {
    final v = controller.vitals;
    String r(Vital x) => v[x].round().toString();
    Widget number(String label, String value, Color color, String key) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: color, fontSize: 12)),
          Text(
            value,
            key: Key(key),
            style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    return Container(
      key: const Key('miniMonitor'),
      height: 150,
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: SweepTrace(buffer: feed.ecg, color: ecgColor, label: strings.ecgLead),
                    ),
                    Expanded(
                      child: SweepTrace(buffer: feed.pleth, color: plethColor, label: strings.pleth),
                    ),
                    Expanded(
                      child: SweepTrace(buffer: feed.co2, color: co2Color, label: strings.co2Trace),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 190,
                child: Wrap(
                  children: [
                    number(strings.heartRate, r(Vital.heartRate), ecgColor, 'mini.hr'),
                    number(strings.spo2, r(Vital.spo2), plethColor, 'mini.spo2'),
                    number(strings.nibp, '${r(Vital.systolic)}/${r(Vital.diastolic)}', nibpColor, 'mini.nibp'),
                    number(strings.etco2, r(Vital.etco2), co2Color, 'mini.etco2'),
                    number(strings.respRate, r(Vital.respRate), respColor, 'mini.rr'),
                  ],
                ),
              ),
            ],
          ),
          if (controller.paused)
            Center(
              child: Text(
                strings.paused,
                style: const TextStyle(color: simColor, fontSize: 24, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

/// Human-readable text of a log entry, in the current UI language.
String logText(LogEntry e) => switch (e.kind) {
  LogKind.vitalChange => strings.logVitalChange(e.vital!, '${e.value!.round()}', e.over!),
  LogKind.paused => strings.logPaused,
  LogKind.resumed => strings.logResumed,
  LogKind.note => strings.logNote(e.text!),
};

class _VerticalScale extends StatelessWidget {
  const _VerticalScale({required this.vital, required this.value, required this.color, required this.onChanged});
  final Vital vital;
  final double value;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final span = vital.max - vital.min;
      final height = box.maxHeight - 28;
      if (height <= 0) return const SizedBox.shrink();
      final y = height * (vital.max - value) / span;
      final divisions = height >= 130 ? 5 : 2;
      void move(double dy) => onChanged(vital.clamp(vital.max - (dy - 14) * span / height).roundToDouble());
      return Semantics(
        label: strings.vitalName(vital),
        value: '${value.round()}',
        increasedValue: '${vital.clamp(value + vital.step).round()}',
        decreasedValue: '${vital.clamp(value - vital.step).round()}',
        onIncrease: () => onChanged(vital.clamp(value + vital.step)),
        onDecrease: () => onChanged(vital.clamp(value - vital.step)),
        child: GestureDetector(
          key: Key('scale.${vital.name}'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => move(d.localPosition.dy),
          onVerticalDragStart: (d) => move(d.localPosition.dy),
          onVerticalDragUpdate: (d) => move(d.localPosition.dy),
          child: Center(
            child: SizedBox(
              width: 72,
              height: box.maxHeight,
              child: Stack(
                children: [
                  Positioned(left: 14, top: 14, bottom: 14, width: 6, child: ColoredBox(color: borderColor)),
                  Positioned(
                    left: 14,
                    top: y + 14,
                    bottom: 14,
                    width: 6,
                    child: ColoredBox(color: color),
                  ),
                  for (int i = 0; i <= divisions; i++)
                    Positioned(
                      left: 32,
                      top: height * i / divisions,
                      height: 28,
                      right: 0,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '– ${(vital.max - span * i / divisions).round()}',
                          style: const TextStyle(color: dimColor, fontSize: 12),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 4,
                    top: y,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: respColor,
                        border: Border.all(color: color, width: 3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
