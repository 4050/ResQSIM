import 'package:flutter/widgets.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../../l10n/strings.dart';
import '../../link/remote_ventilator.dart';
import '../../platform/platform.dart';
import '../../shared/ui/controls.dart';
import '../../shared/ui/tap_counter.dart';
import '../../state/ventilator_controller.dart';
import '../pairing/code_pairing_screen.dart';
import '../pairing/device_pairing_view_model.dart';
import '../pairing/station_panel.dart';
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
  late final _device = DevicePairingViewModel(
    NetworkEngine<RemoteVentilator>(
      role: LinkRole.ventilator,
      factories: widget.link,
      createEndpoint: (_, transport) => RemoteVentilator(_controller, transport),
    ),
    native: onIPad,
    invitation: widget.initialCode,
  );
  bool _welcome = true;

  @override
  void initState() {
    super.initState();
    _device.addListener(_refresh);
  }

  void _refresh() {
    setState(() {
      if (_device.remote != null) {
        _welcome = false;
        _panelOpen = false;
      }
    });
  }

  @override
  void dispose() {
    _device.dispose();
    _controller.dispose();
    super.dispose();
  }

  String _remoteStatus(RemoteVentilator remote) {
    if (remote.versionMismatch) return strings.versionMismatch;
    final name = strings.deviceName(LinkRole.instructor);
    if (remote.isConnected) return '$name: ${strings.linkConnected}';
    final k = _device.keeper;
    if (k != null && k.reconnecting) return '$name: ${strings.reconnecting}';
    if (k?.lastProblem case final p?) return '$name: ${strings.reconnectFailed(pairingProblemText(p))}';
    return '$name: ${strings.linkLost}';
  }

  /// Link part of the hidden panel: Connect when standalone; status,
  /// Reconnect and Disconnect when linked.
  Widget _linkSection() {
    final remote = _device.remote;
    if (remote == null) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            _device.unsupported ? strings.pairingUnsupported : strings.deviceName(LinkRole.instructor),
            style: const TextStyle(fontSize: 14),
          ),
          AppButton(strings.showQr, () => _device.begin(station: true), minWidth: 70),
          AppButton(strings.connect, _device.begin, key: const Key('connectToInstructor'), minWidth: 80),
        ],
      );
    }
    final keeper = _device.keeper;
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
              Expanded(
                child: AppButton(strings.disconnect, _device.disconnect, key: const Key('disconnect'), minWidth: 0),
              ),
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
    final remote = _device.remote;
    return Stack(
      children: [
        Positioned.fill(
          child: VentilatorScreen(
            controller: _controller,
            browser: widget.browser,
            connection: remote == null
                ? null
                : ListenableBuilder(
                    listenable: Listenable.merge([remote, ?_device.keeper]),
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
        if (_device.station != null && _welcome && !_panelOpen)
          StationWelcome(_device.station!, () => setState(() => _welcome = false)),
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
                linked: _device.remote != null,
                link: _device.station == null ? _linkSection() : StationPanel(_device.station!),
                onClose: () => setState(() => _panelOpen = false),
                onChangeRole: widget.onChangeRole,
              ),
            ),
          ),
        if (_device.pairing != null)
          Positioned.fill(
            child: CodePairingScreen(
              key: ObjectKey(_device.pairing),
              pairing: _device.pairing!,
              onLegacy: _device.begin,
              initialCode: _device.initialCode,
              onConnected: _device.complete,
              onCancel: _device.cancel,
              onRetry: _device.retry,
            ),
          ),
      ],
    );
  }
}
