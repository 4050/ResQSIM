import 'package:flutter/widgets.dart';

import '../../engine/link_protocol.dart';
import '../../l10n/strings.dart';
import '../../link/code_pairing.dart';
import '../../link/link_keeper.dart';
import '../../link/link_transport.dart';
import '../../link/remote_ventilator.dart';
import '../../link_factories.dart';
import '../../platform/platform.dart';
import '../../platform/station.dart';
import '../../state/ventilator_controller.dart';
import '../core/controls.dart';
import '../core/tap_counter.dart';
import '../pairing/code_pairing_screen.dart';
import 'lung_controls.dart';
import 'ventilator_display.dart';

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

  IPadStation? _station;
  bool _welcome = true;
  bool _fromInvitation = false;
  @override
  void initState() {
    super.initState();
    if (onIPad) {
      _station = IPadStation(LinkRole.ventilator, (_, link) => _linked(link), (_) {
        if (_remote != null) setState(_disposeRemote);
      })..start();
      return;
    }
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
    _station?.dispose();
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
    final existing = _remote;
    if (_station != null && existing != null) {
      existing.attach(transport);
      return;
    }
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
      _welcome = false;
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
    final remote = _remote;
    return Stack(
      children: [
        Positioned.fill(
          child: VentilatorScreen(
            controller: _controller,
            browser: widget.browser,
            connection: remote == null
                ? null
                : ListenableBuilder(
                    listenable: Listenable.merge([remote, ?_keeper]),
                    builder: (_, _) => Text(
                      _remoteStatus(remote),
                      key: const Key('native.ventLink'),
                      style: TextStyle(color: remote.isConnected && !remote.versionMismatch ? ecgColor : simColor),
                    ),
                  ),
          ),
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
        if (_station != null && _welcome && !_panelOpen)
          StationWelcome(_station!, () => setState(() => _welcome = false)),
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
                link: _station == null ? _linkSection() : StationPanel(_station!),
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
