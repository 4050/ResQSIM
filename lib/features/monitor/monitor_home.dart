import 'package:flutter/widgets.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../../l10n/strings.dart';
import '../../link/remote_patient.dart';
import '../../platform/platform.dart';
import '../../shared/patient_display/monitor_screen.dart';
import '../../shared/ui/controls.dart';
import '../../shared/ui/tap_counter.dart';
import '../../state/monitor_feed.dart';
import '../../state/patient_controller.dart';
import '../instructor/instructor_panel.dart';
import '../pairing/code_pairing_screen.dart';
import '../pairing/device_pairing_view_model.dart';
import '../pairing/station_panel.dart';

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
  late final _device = DevicePairingViewModel(
    NetworkEngine<RemotePatient>(
      role: LinkRole.monitor,
      factories: widget.link,
      createEndpoint: (_, transport) => RemotePatient(transport),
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
    _feed.dispose();
    super.dispose();
  }

  void _cornerTap() {
    if (_taps.tap(_now())) setState(() => _panelOpen = true);
  }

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
          _device.unsupported ? strings.pairingUnsupported : strings.deviceName(LinkRole.instructor),
          style: const TextStyle(fontSize: 14),
        ),
      ),
      AppButton(strings.showQr, () => _device.begin(station: true), minWidth: 80),
      AppButton(strings.connectToInstructor, _device.begin, key: const Key('connectToInstructor')),
    ],
  );

  Widget _linkedPanel(RemotePatient remote) => Container(
    color: panelColor,
    padding: const EdgeInsets.all(12),
    child: ListenableBuilder(
      listenable: Listenable.merge([remote, ?_device.keeper]),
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
          if (_device.station != null) StationPanel(_device.station!),
          if (!remote.isConnected && _device.keeper != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                _device.keeper!.reconnecting
                    ? AppButton(strings.cancel, _device.keeper!.cancel, key: const Key('cancelReconnect'))
                    : AppButton(
                        strings.reconnect,
                        _device.keeper!.reconnect,
                        key: const Key('reconnect'),
                        selected: true,
                      ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (_device.station == null)
                Expanded(
                  child: AppButton(strings.disconnect, _device.disconnect, key: const Key('disconnect'), minWidth: 0),
                ),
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
    final k = _device.keeper;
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
            controller: _device.remote ?? _controller,
            feed: _feed,
            browser: widget.browser,
            badge: _device.remote == null ? null : _linkBadge(_device.remote!),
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
        if (_device.station != null && _welcome && !_panelOpen)
          StationWelcome(_device.station!, () => setState(() => _welcome = false)),
        if (_panelOpen)
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: 560,
            child: SafeArea(
              child: _device.remote != null
                  ? _linkedPanel(_device.remote!)
                  : InstructorPanel(
                      controller: _controller,
                      feed: _feed,
                      devices: _device.station == null ? _devices() : StationPanel(_device.station!),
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
