import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../engine/link_protocol.dart';
import '../../engine/ventilator.dart';
import '../../l10n/strings.dart';
import '../../link/code_pairing.dart';
import '../../link/device_link.dart';
import '../../link/instructor_link.dart';
import '../../link/link_keeper.dart';
import '../../link/link_transport.dart';
import '../../link/pairing_room.dart';
import '../../link/qr_payload.dart';
import '../../link/ventilator_link.dart';
import '../../link_factories.dart';
import '../../platform/platform.dart';
import '../../platform/station.dart';
import '../../state/monitor_feed.dart';
import '../../state/patient_controller.dart';
import '../core/controls.dart';
import '../monitor/monitor_screen.dart';
import '../pairing/code_pairing_screen.dart';
import '../pairing/qr_pairing.dart';
import 'instructor_panel.dart';
import 'instructor_ventilator.dart';

/// Instructor tablet, device pairing and remote controls.
class InstructorHome extends StatefulWidget {
  const InstructorHome({super.key, this.browser, this.onChangeRole, this.link = const LinkFactories()});

  final Browser? browser;
  final VoidCallback? onChangeRole;
  final LinkFactories link;

  @override
  State<InstructorHome> createState() => _InstructorHomeState();
}

class _InstructorHomeState extends State<InstructorHome> {
  final _controller = PatientController();
  final _feed = MonitorFeed();
  CodePairing? _pairing;
  bool _linkUnsupported = false;
  PairingRoom? _room;
  bool _showInvitation = false;
  LinkRole? _directRole;

  IPadStation? _station;

  @override
  void initState() {
    super.initState();
    if (onIPad) {
      _station = IPadStation(LinkRole.instructor, (role, link) => _attachDevice(role, link, null), (role) {
        if (_links.containsKey(role)) setState(() => _disposeLink(role));
      })..start();
    }
  }

  void _openRoom() {
    final vacant = {LinkRole.monitor, LinkRole.ventilator}..removeAll(_links.keys);
    if (vacant.isEmpty) return;
    _room?.dispose();
    final relay = widget.link.relay();
    if (relay == null) {
      setState(() {
        _room = null;
        _linkUnsupported = true;
      });
      return;
    }
    final room = PairingRoom(relay: relay, connector: widget.link.connector, onJoined: _attachDevice);
    setState(() {
      _linkUnsupported = false;
      _room = room;
      _showInvitation = false;
    });
    unawaited(room.open(vacant));
  }

  void _closeRoom() {
    _room?.dispose();
    setState(() => _room = null);
  }

  /// Links to the other iPads (monitor, ventilator), once paired.
  final Map<LinkRole, DeviceLink> _links = {};

  /// Pair a device again with the same code after its link dropped.
  final Map<LinkRole, LinkKeeper> _keepers = {};

  @override
  void dispose() {
    _station?.dispose();
    _room?.dispose();
    _pairing?.dispose();
    for (final role in [..._links.keys]) {
      _disposeLink(role);
    }
    _controller.dispose();
    _feed.dispose();
    super.dispose();
  }

  void _disposeLink(LinkRole role) {
    _keepers.remove(role)?.dispose();
    final l = _links.remove(role);
    if (l != null) {
      l.transport.close();
      l.dispose();
    }
  }

  void _startPairing(LinkRole device) {
    _closeRoom();
    _pairing?.dispose();
    final flow = device == LinkRole.instructor
        ? widget.link.deviceFlow(device, vacant: {LinkRole.monitor, LinkRole.ventilator}..removeAll(_links.keys))
        : widget.link.instructorFlow(device);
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
    final role = _pairing?.matchedRole ?? _pairing?.peerRole ?? LinkRole.monitor;
    _stopPairing(closeConnection: false);
    _attachDevice(role, transport, code);
  }

  void _attachDevice(LinkRole role, LinkTransport transport, String? code) {
    final existing = _links[role];
    if (_station != null && existing != null) {
      existing.attach(transport);
      return;
    }
    _disposeLink(role);
    final DeviceLink link = role == LinkRole.ventilator
        ? VentilatorLink(_controller, transport)
        : InstructorLink(_controller, transport);
    setState(() {
      _links[role] = link;
      if (code != null) {
        _keepers[role] = LinkKeeper(
          code: code,
          isInstructor: true,
          newPairing: () => widget.link.instructorFlow(role, code: code),
          onLinked: (t) {
            final old = link.transport;
            link.attach(t);
            old.close();
          },
        )..watch(transport);
      }
    });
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
                        () {
                          _closeRoom();
                          setState(() => _directRole = role);
                        },
                        key: Key('direct.${role.name}'),
                        minWidth: 0,
                      ),
                    ),
                  if (canConnect)
                    Flexible(
                      child: AppButton(
                        strings.connect,
                        () => _startPairing(role),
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
      return row(_linkUnsupported ? strings.pairingUnsupported : strings.linkNotConnected, dimColor);
    }
    final keeper = _keepers[role];
    return ListenableBuilder(
      listenable: Listenable.merge([link, ?keeper]),
      builder: (_, _) {
        if (link.versionMismatch) return row(strings.versionMismatch, simColor);
        if (link.deviceConnected) {
          final transport = link.transport;
          if (transport is RouteDiagnostics) {
            final diagnostics = transport as RouteDiagnostics;
            return StreamBuilder<String>(
              key: ObjectKey(transport),
              stream: diagnostics.routeChanges,
              initialData: diagnostics.route,
              builder: (_, snapshot) {
                final path = snapshot.data ?? '';
                return row(
                  path.isEmpty ? strings.linkConnected : '${strings.linkConnected} · $path',
                  path.startsWith('TURN') ? accentColor : ecgColor,
                  canConnect: false,
                );
              },
            );
          }
          return row(strings.linkConnected, ecgColor, canConnect: false);
        }
        if (link.isConnected) return row(strings.pairingConnecting, simColor);
        if (keeper == null) return row(strings.linkLost, const Color(0xFFFF6262));
        if (keeper.reconnecting) {
          return row(
            keeper.recovering ? strings.reconnecting : strings.reconnectWaiting(spacedCode(keeper.code)),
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
            () {
              if (!keeper.recovering && _room?.code == keeper.code) _closeRoom();
              keeper.reconnect();
            },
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
        if (!active && _links.length < 2)
          AppButton(
            strings.scanDevice,
            () => _startPairing(LinkRole.instructor),
            key: const Key('scanDevice'),
            minWidth: 100,
            primary: true,
          ),
        if (active)
          AppButton(strings.closeRoom, _closeRoom, key: const Key('closeRoom'))
        else if (_links.length < 2)
          AppButton(strings.openRoom, _openRoom, key: const Key('openRoom'), minWidth: 100),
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
      monitor: (focus) =>
          MonitorScreen(controller: _controller, feed: _feed, browser: widget.browser, embedded: true, focus: focus),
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
    if (_directRole case final role?) {
      return Stack(
        children: [
          Positioned.fill(child: main),
          Positioned.fill(
            child: DirectPairing(
              role: role,
              instructor: true,
              onCancel: () => setState(() => _directRole = null),
              onConnected: (transport) {
                _directRole = null;
                _attachDevice(role, transport, null);
              },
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
              onConnected: _linked,
              onCancel: _stopPairing,
              onRetry: () {
                final role = _pairing!.peerRole;
                _stopPairing();
                _startPairing(role);
              },
            ),
          ),
      ],
    );
  }
}

class _RouteBadge extends StatelessWidget {
  const _RouteBadge({required this.link, required this.retrying, required this.label});
  final DeviceLink? link;
  final bool retrying;
  final String label;
  @override
  Widget build(BuildContext context) {
    final device = link;
    final transport = device?.transport;
    Widget badge(String path) {
      final color = device == null
          ? dimColor
          : device.versionMismatch || device.delivery.stalled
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
    Widget measured(String route) => ListenableBuilder(
      listenable: device.delivery,
      builder: (_, _) {
        final elapsed = device.delivery.roundTrip;
        if (elapsed == null) return badge(route);
        final timing = device.delivery.stalled ? strings.ackDelayed : strings.ackLatency(elapsed.inMilliseconds);
        return badge(route.isEmpty ? timing : '$route · $timing');
      },
    );
    if (transport is! RouteDiagnostics) return measured('');
    final diagnostics = transport as RouteDiagnostics;
    return StreamBuilder<String>(
      key: ObjectKey(transport),
      stream: diagnostics.routeChanges,
      initialData: diagnostics.route,
      builder: (_, snapshot) => measured(snapshot.data ?? ''),
    );
  }
}
