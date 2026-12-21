import 'package:flutter/widgets.dart';
import 'package:resqsim_network/network_engine.dart';

import '../../engine/link_protocol.dart';
import '../../l10n/strings.dart';
import '../../link/code_pairing.dart';
import '../../link/link_keeper.dart';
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
  late final _network = NetworkEngine<RemoteVentilator>(
    role: LinkRole.ventilator,
    factories: widget.link,
    createEndpoint: (_, transport) => RemoteVentilator(_controller, transport),
  );
  IPadStation? get _station => _network.station;
  CodePairing? get _pairing => _network.pairing;
  bool _linkUnsupported = false;
  RemoteVentilator? get _remote => _network.links[LinkRole.ventilator];
  LinkKeeper? get _keeper => _network.keepers[LinkRole.ventilator];
  bool _welcome = true;
  bool _fromInvitation = false;

  @override
  void initState() {
    super.initState();
    _network.addListener(_refresh);
    _fromInvitation = !onIPad && widget.initialCode != null;
    _network.start(native: onIPad, invitation: _fromInvitation);
    _linkUnsupported = _fromInvitation && _pairing == null;
  }

  void _refresh() {
    setState(() {
      if (_remote != null) {
        _welcome = false;
        _panelOpen = false;
      }
    });
  }

  @override
  void dispose() {
    _network.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _stopPairing() => setState(_network.cancel);

  void _startPairing({bool station = false}) {
    _fromInvitation = false;
    setState(() => _linkUnsupported = !_network.begin(LinkRole.ventilator, reverse: station));
  }

  void _disconnect() => _network.disconnect(LinkRole.ventilator);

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
              onConnected: _network.completePairing,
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
