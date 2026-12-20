import 'package:flutter/widgets.dart';

import '../../engine/link_protocol.dart';
import '../../l10n/strings.dart';
import '../../link/code_pairing.dart';
import '../../link/link_keeper.dart';
import '../../link/link_transport.dart';
import '../../link/remote_patient.dart';
import '../../link_factories.dart';
import '../../platform/platform.dart';
import '../../platform/station.dart';
import '../../state/monitor_feed.dart';
import '../../state/patient_controller.dart';
import '../core/controls.dart';
import '../core/tap_counter.dart';
import '../instructor/instructor_panel.dart';
import '../pairing/code_pairing_screen.dart';
import 'monitor_screen.dart';

/// Patient monitor role (one-iPad mode): the monitor fills the screen and the
/// instructor panel is hidden. A triple tap in the top-right corner opens it.
class OneIpadHome extends StatefulWidget {
  const OneIpadHome({
    super.key,
    this.initialCode,
    this.browser,
    this.clock,
    this.onChangeRole,
    this.link = const LinkFactories(),
  });

  final String? initialCode;
  final Browser? browser;
  final Duration Function()? clock;
  final VoidCallback? onChangeRole;
  final LinkFactories link;

  /// Size of the invisible corner that opens the panel.
  static const cornerSize = 88.0;

  @override
  State<OneIpadHome> createState() => _OneIpadHomeState();
}

class _OneIpadHomeState extends State<OneIpadHome> {
  final _controller = PatientController();
  final _feed = MonitorFeed();
  final _taps = TapCounter();
  final _stopwatch = Stopwatch()..start();
  late final Duration Function() _now = widget.clock ?? () => _stopwatch.elapsed;
  bool _panelOpen = false;
  CodePairing? _pairing;
  bool _linkUnsupported = false;

  /// State from the instructor tablet once linked; null in one-iPad mode.
  RemotePatient? _remote;

  /// Pairs again with the same code after the link dropped.
  LinkKeeper? _keeper;

  IPadStation? _station;
  bool _welcome = true;
  bool _fromInvitation = false;
  @override
  void initState() {
    super.initState();
    if (onIPad) {
      _station = IPadStation(LinkRole.monitor, (_, link) => _linked(link), (_) {
        if (_remote != null) setState(_disposeRemote);
      })..start();
      return;
    }
    if (widget.initialCode != null) {
      _fromInvitation = true;
      _pairing = widget.link.deviceFlow(LinkRole.monitor);
      _linkUnsupported = _pairing == null;
    } else if (widget.link.stationOnLaunch) {
      _pairing = widget.link.instructorFlow(LinkRole.monitor, reverse: true);
    }
  }

  @override
  void dispose() {
    _station?.dispose();
    _pairing?.dispose();
    _disposeRemote();
    _controller.dispose();
    _feed.dispose();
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

  void _cornerTap() {
    if (_taps.tap(_now())) setState(() => _panelOpen = true);
  }

  void _startPairing({bool station = false}) {
    _fromInvitation = false;
    _pairing?.dispose();
    final flow = station
        ? widget.link.instructorFlow(LinkRole.monitor, reverse: true)
        : widget.link.deviceFlow(LinkRole.monitor);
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
    final existing = _remote;
    if (_station != null && existing != null) {
      existing.attach(transport);
      return;
    }
    final code = _pairing?.code;
    _stopPairing(closeConnection: false);
    _disposeRemote();
    final remote = RemotePatient(transport);
    setState(() {
      _remote = remote;
      _keeper = code == null
          ? null
          : (LinkKeeper(
              code: code,
              isInstructor: false,
              newPairing: () => widget.link.deviceFlow(LinkRole.monitor),
              onLinked: (t) {
                final old = remote.transport;
                remote.attach(t);
                old.close();
              },
            )..watch(transport));
      _welcome = false;
      _panelOpen = false;
    });
  }

  void _disconnect() => setState(_disposeRemote);

  Widget _linkBadge(RemotePatient remote) => ListenableBuilder(
    listenable: remote,
    builder: (_, _) => Container(
      key: const Key('linkBadge'),
      width: 10,
      height: 10,
      decoration: BoxDecoration(shape: BoxShape.circle, color: remote.isConnected ? ecgColor : simColor),
    ),
  );

  Widget _devices() => Row(
    children: [
      Expanded(
        child: Text(
          _linkUnsupported ? strings.pairingUnsupported : strings.deviceName(LinkRole.instructor),
          style: const TextStyle(fontSize: 14),
        ),
      ),
      AppButton(strings.showQr, () => _startPairing(station: true), minWidth: 80),
      AppButton(strings.connectToInstructor, _startPairing, key: const Key('connectToInstructor')),
    ],
  );

  Widget _linkedPanel(RemotePatient remote) => Container(
    color: panelColor,
    padding: const EdgeInsets.all(12),
    child: ListenableBuilder(
      listenable: Listenable.merge([remote, ?_keeper]),
      builder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(strings.instructorTitle, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const Spacer(),
              AppButton(strings.close, () => setState(() => _panelOpen = false), minWidth: 90),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            strings.controlledByInstructor,
            key: const Key('controlledByInstructor'),
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(
            remote.versionMismatch
                ? strings.versionMismatch
                : '${strings.deviceName(LinkRole.instructor)}: ${_remoteStatus(remote)}',
            key: const Key('remoteStatus'),
            style: TextStyle(color: remote.isConnected && !remote.versionMismatch ? ecgColor : simColor),
          ),
          if (_station != null) StationPanel(_station!),
          if (!remote.isConnected && _keeper != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                _keeper!.reconnecting
                    ? AppButton(strings.cancel, _keeper!.cancel, key: const Key('cancelReconnect'))
                    : AppButton(strings.reconnect, _keeper!.reconnect, key: const Key('reconnect'), selected: true),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (_station == null)
                Expanded(child: AppButton(strings.disconnect, _disconnect, key: const Key('disconnect'), minWidth: 0)),
              if (widget.onChangeRole != null)
                Expanded(child: AppButton(strings.changeRole, widget.onChangeRole, minWidth: 0)),
            ],
          ),
        ],
      ),
    ),
  );

  String _remoteStatus(RemotePatient remote) {
    if (remote.isConnected) return strings.linkConnected;
    final k = _keeper;
    if (k != null && k.reconnecting) return strings.reconnecting;
    if (k?.lastProblem case final p?) return strings.reconnectFailed(pairingProblemText(p));
    return strings.linkLost;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: MonitorScreen(
            controller: _remote ?? _controller,
            feed: _feed,
            browser: widget.browser,
            badge: _remote == null ? null : _linkBadge(_remote!),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          width: OneIpadHome.cornerSize,
          height: OneIpadHome.cornerSize,
          child: GestureDetector(
            key: const Key('panelCorner'),
            behavior: HitTestBehavior.translucent,
            onTap: _cornerTap,
          ),
        ),
        if (_station != null && _welcome && !_panelOpen)
          StationWelcome(_station!, () => setState(() => _welcome = false)),
        if (_panelOpen)
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: 560,
            child: SafeArea(
              child: _remote != null
                  ? _linkedPanel(_remote!)
                  : InstructorPanel(
                      controller: _controller,
                      feed: _feed,
                      devices: _station == null ? _devices() : StationPanel(_station!),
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
