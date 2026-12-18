import 'dart:async';

import 'package:flutter/widgets.dart';

import 'platform/station.dart';

import 'engine/link_protocol.dart';
import 'l10n/strings.dart';
import 'link_factories.dart';
import 'engine/vent_alarms.dart';
import 'engine/ventilator.dart';
import 'link/device_link.dart';
import 'link/instructor_link.dart';
import 'link/link_keeper.dart';
import 'link/pairing_room.dart';
import 'link/link_transport.dart';
import 'link/code_pairing.dart';
import 'link/remote_patient.dart';
import 'link/ventilator_link.dart';
import 'platform/platform.dart';
import 'ui/controls.dart';
import 'ui/display_style.dart';
import 'ui/qr_pairing.dart';
import 'link/qr_payload.dart';
import 'platform/qr.dart';
import 'ui/role_select_screen.dart';
import 'ui/instructor_panel.dart';
import 'ui/monitor_feed.dart';
import 'ui/monitor_screen.dart';
import 'ui/code_pairing_screen.dart';
import 'ui/patient_controller.dart';
import 'ui/tap_counter.dart';
import 'ui/ventilator_screen.dart';

export 'link_factories.dart';
export 'ui/role_select_screen.dart';

void main() {
  runApp(const ResQSimApp());
}

class ResQSimApp extends StatelessWidget {
  const ResQSimApp({super.key, this.browser, this.clock, this.link = const LinkFactories()});

  /// Browser features; tests pass a stub.
  final Browser? browser;

  /// WebRTC and the pairing relay for linking devices; tests pass fakes.
  final LinkFactories link;

  /// Time source for the hidden-panel tap detection; tests pass a fake.
  final Duration Function()? clock;

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: 'ResQSim',
      color: bgColor,
      debugShowCheckedModeBanner: false,
      textStyle: const TextStyle(fontFamily: 'Roboto', color: Color(0xFFFFFFFF)),
      // An Overlay is needed by text input (the note field); there is no
      // Navigator because screens are switched by RoleHome.
      builder: (context, _) => Overlay(
        initialEntries: [
          OverlayEntry(
            builder: (_) => RoleHome(browser: browser, clock: clock, link: link),
          ),
        ],
      ),
    );
  }
}

/// Shows the role choice at launch, then the screen for that role.
class RoleHome extends StatefulWidget {
  const RoleHome({super.key, this.browser, this.clock, this.link = const LinkFactories()});

  final Browser? browser;
  final Duration Function()? clock;
  final LinkFactories link;

  @override
  State<RoleHome> createState() => _RoleHomeState();
}

class _RoleHomeState extends State<RoleHome> {
  late final _preferences = widget.browser ?? Browser();
  late String _ventMode = _preferences.ventMode;
  late String _monitorMode = _preferences.monitorMode;
  AppRole? _role;
  String? _invitation;
  @override
  void initState() {
    super.initState();
    _invitation = takeInvitation();
  }

  void _choose(AppRole? role) => setState(() {
    if (role == null || role == AppRole.instructor) _invitation = null;
    _role = role;
  });

  @override
  Widget build(BuildContext context) {
    return DisplayStyle(
      monitorMode: _monitorMode,
      ventMode: _ventMode,
      selectVent: (value) {
        _preferences.ventMode = value;
        setState(() => _ventMode = value);
      },
      select: (value) {
        // Persist the inherited legacy choice before changing the monitor.
        _preferences.ventMode = _ventMode;
        _preferences.monitorMode = value;
        setState(() => _monitorMode = value);
      },
      child: switch (_role) {
        null => RoleSelectScreen(onSelected: _choose, invitation: _invitation),
        AppRole.monitor => OneIpadHome(
          browser: widget.browser,
          clock: widget.clock,
          initialCode: _invitation,
          link: widget.link,
          onChangeRole: () => _choose(null),
        ),
        AppRole.ventilator => VentilatorHome(
          browser: widget.browser,
          clock: widget.clock,
          initialCode: _invitation,
          link: widget.link,
          onChangeRole: () => _choose(null),
        ),
        AppRole.instructor => InstructorHome(
          browser: widget.browser,
          link: widget.link,
          onChangeRole: () => _choose(null),
        ),
      },
    );
  }
}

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

/// Instructor tablet role: the monitor and the instructor panel side by side,
/// nothing hidden. Until the two-iPad link exists, the patient runs on this
/// tablet.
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

  Widget _alarmControls(VentilatorLink vent) {
    final report = vent.status;
    final ack = report?.manual;
    final standby = report?.standby ?? false;
    final ready = vent.ventilatorConnected && !vent.versionMismatch && ack != null;
    final pending = ack != null && (ack.length != vent.manual.length || !ack.containsAll(vent.manual));
    final status = !vent.ventilatorConnected
        ? strings.linkLost
        : report == null
        ? strings.ventWaiting
        : !ready
        ? strings.versionMismatch
        : standby
        ? strings.standby
        : pending
        ? strings.ventWaiting
        : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: panelColor, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(strings.ventAlarms, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              ),
              if (status.isNotEmpty)
                Flexible(
                  child: Text(status, style: const TextStyle(color: simColor, fontSize: 12)),
                ),
              AppButton(
                strings.clearEntry,
                vent.manual.isEmpty ? null : vent.clearAlarms,
                key: const Key('alarm.clear'),
                minWidth: 0,
              ),
            ],
          ),
          for (int i = 0; i < VentAlarms.manualChoices.length; i += 2)
            Row(
              children: [
                for (final alarm in VentAlarms.manualChoices.skip(i).take(2))
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final selected = vent.manual.contains(alarm);
                        final confirmed = ack?.contains(alarm) == true && !standby;
                        final name = switch (alarm) {
                          VentAlarm.highPressure => strings.highPeak,
                          VentAlarm.disconnect => strings.openCircuit,
                          VentAlarm.lowVolume => strings.lowVte,
                          VentAlarm.lowMinute => strings.lowMinute,
                          _ => throw StateError('Unsupported manual alarm'),
                        };
                        return AppButton(
                          selected && confirmed
                              ? '!  $name'
                              : selected
                              ? '...  $name'
                              : name,
                          selected || (ready && !standby) ? () => vent.toggleAlarm(alarm) : null,
                          key: Key('alarm.${alarm.name}'),
                          minWidth: 0,
                          selected: selected,
                          primary: selected && confirmed,
                        );
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// The linked ventilator: the lung the instructor sets, and what the
  /// students set and the machine measures.
  Widget _ventilator(VentilatorLink vent) => ListenableBuilder(
    listenable: vent,
    builder: (_, _) {
      final st = vent.status;
      return Column(
        key: const Key('ventilatorSection'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _alarmControls(vent),
          LungControls(lung: vent.lung, onChanged: vent.setLung, onFault: vent.toggleFault, compact: true),
          Text(
            st == null
                ? strings.ventWaiting
                : st.standby
                ? strings.standby
                : ventSettingsSummary(st.settings),
            key: const Key('vent.settings'),
            style: const TextStyle(color: dimColor, fontSize: 13),
          ),
          if (st != null && !st.standby)
            Text(
              ventReadingsSummary(st.settings, st.measurements),
              key: const Key('vent.readings'),
              style: const TextStyle(color: dimColor, fontSize: 13),
            ),
        ],
      );
    },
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
      ventilation: vent is VentilatorLink ? _ventilator(vent) : null,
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

/// "VC-CMV · Vt mL 500 · f /min 14 · ..." for the instructor tablet; only the
/// settings the mode uses.
String ventSettingsSummary(VentSettings settings) => [
  strings.ventModeName(settings.mode),
  for (final s in VentSetting.values)
    if (s.usedIn(settings.mode))
      '${strings.ventSettingName(s)} ${settings[s].toStringAsFixed(s == VentSetting.inspTime ? 1 : 0)}',
].join(' · ');

/// Measured values of the last breath, "--" before the first one.
String ventReadingsSummary(VentSettings settings, BreathMeasurements? m) => [
  for (final r in VentReading.values)
    if (r != VentReading.fio2)
      '${strings.ventReadingName(r)} ${switch (r.valueFrom(m, settings)) {
        null => strings.noValue,
        final v => strings.ventReadingValue(r, v.toStringAsFixed(r.decimals)),
      }}',
].join(' · ');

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

    if (device?.deviceConnected != true || transport is! RouteDiagnostics) return badge('');
    final diagnostics = transport as RouteDiagnostics;
    return StreamBuilder<String>(
      key: ObjectKey(transport),
      stream: diagnostics.routeChanges,
      initialData: diagnostics.route,
      builder: (_, snapshot) => badge(snapshot.data ?? ''),
    );
  }
}
