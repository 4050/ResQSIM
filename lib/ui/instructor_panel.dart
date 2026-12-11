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
  Duration(seconds: 10),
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

  @override
  State<InstructorPanel> createState() => _InstructorPanelState();
}

class _InstructorPanelState extends State<InstructorPanel> {
  final Map<Vital, double> _pending = {};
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

  bool get _hasChanges => Vital.values.any((v) => _pending[v] != _c.patient.targetOf(v).roundToDouble());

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
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) => Container(
        color: panelColor,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            const SizedBox(height: 6),
            if (widget.showMirror) ...[MiniMonitor(controller: _c, feed: widget.feed), const SizedBox(height: 6)],
            if (widget.devices != null) ...[widget.devices!, const SizedBox(height: 6)],
            for (final v in Vital.values) _vitalRow(v),
            const SizedBox(height: 4),
            _transitionRow(),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    strings.apply,
                    _hasChanges ? _apply : null,
                    key: const Key('apply'),
                    selected: _hasChanges,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _noteAt == null ? _sessionButtons() : _noteEditor(),
            const SizedBox(height: 8),
            Text(strings.sessionLog, style: const TextStyle(color: dimColor, fontSize: 14)),
            Expanded(child: _log()),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Text(strings.instructorTitle, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(width: 12),
        Text(
          formatClock(_c.elapsed),
          key: const Key('clock'),
          style: TextStyle(fontSize: 20, color: _c.paused ? simColor : dimColor),
        ),
        const Spacer(),
        if (widget.onClose != null) AppButton(strings.close, widget.onClose, minWidth: 90),
      ],
    );
  }

  Widget _vitalRow(Vital vital) {
    final current = _c.vitals[vital].round();
    final pending = _pending[vital]!;
    final changed = pending != _c.patient.targetOf(vital).roundToDouble();
    return Row(
      children: [
        SizedBox(width: 110, child: Text(strings.vitalName(vital), style: const TextStyle(fontSize: 14))),
        SizedBox(
          width: 40,
          child: Text(
            '$current',
            key: Key('current.${vital.name}'),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 14, color: dimColor),
          ),
        ),
        AppButton(
          '−',
          () => _setPending(vital, _pending[vital]! - vital.step),
          key: Key('minus.${vital.name}'),
          minWidth: 44,
        ),
        Expanded(
          child: ValueSlider(value: pending, min: vital.min, max: vital.max, onChanged: (x) => _setPending(vital, x)),
        ),
        AppButton(
          '+',
          () => _setPending(vital, _pending[vital]! + vital.step),
          key: Key('plus.${vital.name}'),
          minWidth: 44,
        ),
        SizedBox(
          width: 44,
          child: Text(
            '${pending.round()}',
            key: Key('pending.${vital.name}'),
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: changed ? accentColor : null),
          ),
        ),
      ],
    );
  }

  Widget _transitionRow() {
    return Row(
      children: [
        SizedBox(width: 110, child: Text(strings.transition, style: const TextStyle(fontSize: 14))),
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
            _c.paused ? strings.resume : strings.pause,
            _c.togglePause,
            key: const Key('pause'),
            selected: _c.paused,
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
