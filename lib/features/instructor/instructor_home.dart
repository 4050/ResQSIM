import 'package:flutter/widgets.dart';
import 'package:resqsim_network/resqsim_network.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

import '../../l10n/strings.dart';
import '../../link/device_link.dart';
import '../../link/ventilator_link.dart';
import '../../platform/platform.dart';
import '../../shared/patient_display/monitor_screen.dart';
import '../../shared/ui/controls.dart';
import '../../state/monitor_feed.dart';
import '../../state/patient_controller.dart';
import '../pairing/code_pairing_screen.dart';
import '../pairing/qr_pairing.dart';
import '../pairing/station_panel.dart';
import 'instructor_panel.dart';
import 'instructor_session_view_model.dart';
import 'instructor_ventilator.dart';

/// Instructor tablet, device pairing and remote controls.
class InstructorHome extends StatefulWidget {
  const InstructorHome({super.key, this.browser, this.onChangeRole, required this.createSession});

  final Browser? browser;
  final VoidCallback? onChangeRole;
  final NetworkEngine<DeviceLink> Function(PatientController) createSession;

  @override
  State<InstructorHome> createState() => _InstructorHomeState();
}

class _InstructorHomeState extends State<InstructorHome> {
  final _controller = PatientController();
  final _feed = MonitorFeed();
  late final _network = InstructorSessionViewModel(widget.createSession(_controller));
  IPadStation? get _station => _network.station;
  CodePairing? get _pairing => _network.pairing;
  PairingRoom? get _room => _network.room;
  Map<LinkRole, DeviceLink> get _links => _network.links;
  Map<LinkRole, LinkKeeper> get _keepers => _network.keepers;
  bool _showInvitation = false;

  @override
  void initState() {
    super.initState();
    _network.addListener(_refresh);
  }

  void _refresh() {
    setState(() {});
  }

  @override
  void dispose() {
    _network.dispose();
    _controller.dispose();
    _feed.dispose();
    super.dispose();
  }

  Widget _deviceRow(LinkRole role) {
    final link = _links[role];
    Widget row(String status, Color color, {bool canConnect = true, Widget? extra}) => Container(
      key: Key('device.${role.name}'),
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      constraints: const BoxConstraints(minHeight: 56),
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: .4)),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 9),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strings.deviceName(role), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(
                  status,
                  key: Key('linkStatus.${role.name}'),
                  style: TextStyle(fontSize: 13, color: color),
                ),
              ],
            ),
          ),
          if (canConnect || extra != null)
            Expanded(
              flex: 4,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (extra != null) Flexible(child: extra),
                  if (canConnect && extra == null && _room?.code == null)
                    Flexible(
                      child: AppButton(
                        strings.directQr,
                        () => _network.beginDirect(role),
                        key: Key('direct.${role.name}'),
                        minWidth: 0,
                      ),
                    ),
                  if (canConnect)
                    Flexible(
                      child: AppButton(
                        strings.connect,
                        () => _network.begin(role),
                        key: Key('connect.${role.name}'),
                        minWidth: 0,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    if (link == null) {
      final room = _room;
      if (room != null && !room.closed) {
        final failure = room.failure(role);
        if (failure != null) {
          return row(
            pairingProblemText(failure),
            simColor,
            canConnect: false,
            extra: AppButton(strings.retry, () => room.retry(role), minWidth: 100),
          );
        }
        final connecting = room.step(role) == CodeStep.connecting;
        return row(
          connecting ? strings.pairingConnecting : strings.roomWaiting,
          connecting ? simColor : dimColor,
          canConnect: false,
        );
      }
      return row(_network.unsupported ? strings.pairingUnsupported : strings.linkNotConnected, dimColor);
    }
    final keeper = _keepers[role];
    return ListenableBuilder(
      listenable: Listenable.merge([link, link.delivery, ?keeper]),
      builder: (_, _) {
        final status = _network.status(role);
        if (status == DeviceLinkStatus.mismatch) return row(strings.versionMismatch, simColor);
        if (status == DeviceLinkStatus.connected) {
          return _withRoute(link, (route) {
            final details = _deliveryDetails(link, route);
            return row(
              details.isEmpty ? strings.linkConnected : '${strings.linkConnected} · $details',
              _warning(link) ? simColor : ecgColor,
              canConnect: false,
            );
          });
        }
        if (status == DeviceLinkStatus.connecting) return row(strings.pairingConnecting, simColor);
        if (keeper == null) return row(strings.linkLost, const Color(0xFFFF6262));
        if (status == DeviceLinkStatus.recovering || status == DeviceLinkStatus.waiting) {
          return row(
            status == DeviceLinkStatus.recovering
                ? strings.reconnecting
                : strings.reconnectWaiting(spacedCode(keeper.code)),
            simColor,
            canConnect: false,
            extra: AppButton(strings.cancel, keeper.cancel, key: Key('cancelReconnect.${role.name}'), minWidth: 100),
          );
        }
        final problem = keeper.lastProblem;
        return row(
          problem == null ? strings.linkLost : strings.reconnectFailed(pairingProblemText(problem)),
          const Color(0xFFFF6262),
          extra: AppButton(
            strings.reconnect,
            () => _network.reconnect(role),
            key: Key('reconnect.${role.name}'),
            selected: true,
            minWidth: 100,
          ),
        );
      },
    );
  }

  Widget _roomHeader() {
    final room = _room;
    final active = room != null && !room.closed;
    final code = room?.code;
    return Row(
      children: [
        Expanded(
          child: Text(
            active
                ? (code == null ? strings.pairingStarting : strings.roomCode(spacedCode(code)))
                : room?.problem != null
                ? pairingProblemText(room!.problem!)
                : strings.devicesTitle,
            key: const Key('roomStatus'),
            style: TextStyle(
              fontSize: code == null ? 14 : 23,
              fontWeight: code == null ? FontWeight.normal : FontWeight.w700,
              color: room?.problem != null
                  ? simColor
                  : active
                  ? accentColor
                  : dimColor,
            ),
          ),
        ),
        if (code != null)
          AppButton(
            strings.showQr,
            () => setState(() => _showInvitation = true),
            minWidth: 90,
            key: const Key('showRoomQr'),
          ),
        if (!active && _network.hasVacancy)
          AppButton(
            strings.scanDevice,
            () => _network.begin(LinkRole.instructor),
            key: const Key('scanDevice'),
            minWidth: 100,
            primary: true,
          ),
        if (active)
          AppButton(strings.closeRoom, _network.closeRoom, key: const Key('closeRoom'))
        else if (_network.hasVacancy)
          AppButton(
            strings.openRoom,
            () {
              _showInvitation = false;
              _network.openRoom();
            },
            key: const Key('openRoom'),
            minWidth: 100,
          ),
      ],
    );
  }

  Widget _devices() => ListenableBuilder(
    listenable: Listenable.merge([_room]),
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_roomHeader(), _deviceRow(LinkRole.monitor), _deviceRow(LinkRole.ventilator)],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final vent = _links[LinkRole.ventilator];
    final main = InstructorPanel(
      key: const Key('instructorPanel'),
      controller: _controller,
      feed: _feed,
      showMirror: false,
      devices: _station == null ? _devices() : StationPanel(_station!),
      onChangeRole: widget.onChangeRole,
      monitor: (focus, onTrace) => MonitorScreen(
        controller: _controller,
        feed: _feed,
        browser: widget.browser,
        embedded: true,
        focus: focus,
        onTrace: onTrace,
      ),
      linkSummary: ListenableBuilder(
        listenable: Listenable.merge([..._links.values, ..._keepers.values]),
        builder: (_, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final role in [LinkRole.monitor, LinkRole.ventilator]) ...[
              _RouteBadge(
                link: _links[role],
                retrying: _keepers[role]?.reconnecting ?? false,
                label: role == LinkRole.monitor ? strings.monitorShort : strings.roleVentilator,
              ),
            ],
          ],
        ),
      ),
      ventilation: vent is VentilatorLink ? instructorVentilator(vent) : null,
      ventSummary: vent is VentilatorLink
          ? ListenableBuilder(
              listenable: vent,
              builder: (_, _) {
                final st = vent.status;
                return Text(
                  !vent.deviceConnected
                      ? strings.linkLost
                      : vent.reportStale
                      ? strings.ventStale
                      : st == null
                      ? strings.ventWaiting
                      : st.standby
                      ? strings.standby
                      : '${strings.ventModeName(st.settings.mode)}     FiO2  ${st.settings[VentSetting.fio2].round()}%     PEEP  ${st.settings[VentSetting.peep].round()}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                );
              },
            )
          : null,
    );
    if (_network.directRole case final role?) {
      return Stack(
        children: [
          Positioned.fill(child: main),
          Positioned.fill(
            child: DirectPairing(
              role: role,
              instructor: true,
              onCancel: _network.cancelDirect,
              onConnected: _network.connectDirect,
            ),
          ),
        ],
      );
    }
    final room = _room;
    if (_showInvitation && room != null && !room.closed) {
      return Stack(
        children: [
          Positioned.fill(child: main),
          Positioned.fill(
            child: ListenableBuilder(
              listenable: room,
              builder: (_, _) {
                final code = room.code;
                if (code == null) return const SizedBox.shrink();
                return QrPanel(
                  hint: '${strings.roomCode(spacedCode(code))} · ${strings.qrRoomHint}',
                  payload: roomInvitation(Uri.base, code),
                  onClose: () => setState(() => _showInvitation = false),
                );
              },
            ),
          ),
        ],
      );
    }

    return Stack(
      children: [
        Positioned.fill(child: main),
        if (_pairing != null)
          Positioned.fill(
            child: CodePairingScreen(
              key: ObjectKey(_pairing),
              pairing: _pairing!,
              onConnected: _network.completePairing,
              onCancel: _network.cancel,
              onRetry: _network.retry,
            ),
          ),
      ],
    );
  }
}

bool _warning(DeviceLink link) => link.delivery.stalled || (link is VentilatorLink && link.reportStale);

String _deliveryDetails(DeviceLink link, String route) {
  final delivery = link.delivery;
  final elapsed = delivery.roundTrip;
  return [
    if (route.isNotEmpty) route,
    if (delivery.stalled)
      elapsed == null ? strings.ackMissing : strings.ackDelayed
    else if (elapsed != null)
      strings.ackLatency(elapsed.inMilliseconds),
    if (link is VentilatorLink && link.reportStale) strings.ventStale,
  ].join(' · ');
}

Widget _withRoute(DeviceLink link, Widget Function(String) builder) {
  final transport = link.transport;
  if (transport is! RouteDiagnostics) return builder('');
  final diagnostics = transport as RouteDiagnostics;
  return StreamBuilder<String>(
    key: ObjectKey(transport),
    stream: diagnostics.routeChanges,
    initialData: diagnostics.route,
    builder: (_, snapshot) => builder(snapshot.data ?? ''),
  );
}

class _RouteBadge extends StatelessWidget {
  const _RouteBadge({required this.link, required this.retrying, required this.label});
  final DeviceLink? link;
  final bool retrying;
  final String label;
  @override
  Widget build(BuildContext context) {
    final device = link;
    Widget badge(String path) {
      final color = device == null
          ? dimColor
          : device.versionMismatch || _warning(device)
          ? simColor
          : device.deviceConnected
          ? (path.startsWith('TURN') ? accentColor : ecgColor)
          : (retrying || device.isConnected)
          ? simColor
          : const Color(0xFFFF6262);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(left: 14, right: 6),
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          Text(path.isEmpty ? label : '$label · $path', style: const TextStyle(fontSize: 15)),
        ],
      );
    }

    if (device == null || !device.deviceConnected || device.versionMismatch) return badge('');
    return _withRoute(
      device,
      (route) =>
          ListenableBuilder(listenable: device.delivery, builder: (_, _) => badge(_deliveryDetails(device, route))),
    );
  }
}
