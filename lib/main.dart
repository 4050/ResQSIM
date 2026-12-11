import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'engine/link_protocol.dart';
import 'l10n/strings.dart';
import 'link/instructor_link.dart';
import 'link/link_transport.dart';
import 'link/pairing_flow.dart';
import 'link/qr_codec.dart';
import 'link/peer_connector.dart';
import 'link/remote_patient.dart';
import 'link/wifi.dart';
import 'platform/link_platform.dart' as link_platform;
import 'platform/platform.dart';
import 'platform/wifi_platform.dart' as wifi_platform;
import 'ui/controls.dart';
import 'ui/instructor_panel.dart';
import 'ui/monitor_feed.dart';
import 'ui/monitor_screen.dart';
import 'ui/pairing_screen.dart';
import 'ui/patient_controller.dart';
import 'ui/tap_counter.dart';
import 'ui/ventilator_screen.dart';
import 'ui/wifi_connect_screen.dart';

void main() {
  runApp(const ResQSimApp());
}

class ResQSimApp extends StatelessWidget {
  const ResQSimApp({super.key, this.browser, this.clock, this.link = const LinkFactories()});

  /// Browser features; tests pass a stub.
  final Browser? browser;

  /// WebRTC and camera for linking devices; tests pass fakes.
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

/// How iPads link. The native app uses Wi-Fi: a server on the instructor
/// tablet that devices find by Bonjour ([wifi], [discovery]). The web build
/// has no sockets and pairs by QR codes over WebRTC ([connector], [camera]).
/// Every factory returns null where its way is not available.
class LinkFactories {
  const LinkFactories({
    this.connector = link_platform.createPeerConnector,
    this.camera = link_platform.createQrCamera,
    this.decode = decodeQr,
    this.wifi = wifi_platform.createWifiNet,
    this.discovery = wifi_platform.createDiscovery,
  });

  final WifiNet? Function() wifi;
  final Discovery? Function() discovery;

  final PeerConnector? Function() connector;
  final QrCamera? Function() camera;

  /// Reads a QR code from a camera frame; replaced in tests.
  final String? Function(int width, int height, Int32List argb) decode;

  /// A pairing flow, or null when linking is not available.
  PairingFlow? instructorFlow(LinkRole device) {
    final c = connector();
    final cam = camera();
    if (c == null || cam == null) return null;
    return PairingFlow.instructor(connector: c, camera: cam, device: device, decode: decode);
  }

  PairingFlow? deviceFlow(LinkRole myRole) {
    final c = connector();
    final cam = camera();
    if (c == null || cam == null) return null;
    return PairingFlow.device(connector: c, camera: cam, myRole: myRole, decode: decode);
  }
}

/// What this iPad is used as, chosen at launch.
enum AppRole { monitor, ventilator, instructor }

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
  AppRole? _role;

  void _choose(AppRole? role) => setState(() => _role = role);

  @override
  Widget build(BuildContext context) {
    return switch (_role) {
      null => RoleSelectScreen(onSelected: _choose),
      AppRole.monitor => OneIpadHome(
        browser: widget.browser,
        clock: widget.clock,
        link: widget.link,
        onChangeRole: () => _choose(null),
      ),
      AppRole.ventilator => VentilatorHome(
        browser: widget.browser,
        clock: widget.clock,
        onChangeRole: () => _choose(null),
      ),
      AppRole.instructor => InstructorHome(
        browser: widget.browser,
        link: widget.link,
        onChangeRole: () => _choose(null),
      ),
    };
  }
}

/// Launch screen: one large choice per role.
class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key, required this.onSelected});

  final ValueChanged<AppRole> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget choice(AppRole role, String title, String hint, Color color) => Expanded(
      child: GestureDetector(
        key: Key('role.${role.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelected(role),
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            border: Border.all(color: color, width: 2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(color: color, fontSize: 36, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(hint, style: const TextStyle(color: dimColor, fontSize: 18)),
            ],
          ),
        ),
      ),
    );

    return ColoredBox(
      color: bgColor,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.simulationLabel,
                style: const TextStyle(color: simColor, fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(strings.roleTitle, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    choice(AppRole.monitor, strings.roleMonitor, strings.roleMonitorHint, ecgColor),
                    choice(AppRole.ventilator, strings.roleVentilator, strings.roleVentilatorHint, pressureColor),
                    choice(AppRole.instructor, strings.roleInstructor, strings.roleInstructorHint, accentColor),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Patient monitor role (one-iPad mode): the monitor fills the screen and the
/// instructor panel is hidden. A triple tap in the top-right corner opens it.
class OneIpadHome extends StatefulWidget {
  const OneIpadHome({super.key, this.browser, this.clock, this.onChangeRole, this.link = const LinkFactories()});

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
  PairingFlow? _pairing;
  bool _linkUnsupported = false;

  /// Native app: sockets for the Wi-Fi link; null on the web.
  late final WifiNet? _wifi = widget.link.wifi();

  /// Native app: the "find the instructor" screen is open.
  bool _choosingInstructor = false;

  /// State from the instructor tablet once linked; null in one-iPad mode.
  RemotePatient? _remote;

  @override
  void dispose() {
    _pairing?.dispose();
    _disposeRemote();
    _controller.dispose();
    _feed.dispose();
    super.dispose();
  }

  void _disposeRemote() {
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

  void _startPairing() {
    if (_wifi != null) {
      setState(() => _choosingInstructor = true);
      return;
    }
    _pairing?.dispose();
    final flow = widget.link.deviceFlow(LinkRole.monitor);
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
    _stopPairing(closeConnection: false);
    _disposeRemote();
    setState(() {
      _remote = RemotePatient(transport);
      _panelOpen = false;
    });
  }

  void _disconnect() => setState(_disposeRemote);

  /// Native app: connect to the chosen instructor; reconnects by itself.
  void _connectWifi(Endpoint endpoint) {
    _disposeRemote();
    setState(() {
      _choosingInstructor = false;
      _remote = RemotePatient(ReconnectingTransport(_wifi!, endpoint));
      _panelOpen = false;
    });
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
          _linkUnsupported ? strings.pairingUnsupported : strings.deviceName(LinkRole.instructor),
          style: const TextStyle(fontSize: 14),
        ),
      ),
      AppButton(strings.connectToInstructor, _startPairing, key: const Key('connectToInstructor')),
    ],
  );

  Widget _linkedPanel(RemotePatient remote) => Container(
    color: panelColor,
    padding: const EdgeInsets.all(12),
    child: ListenableBuilder(
      listenable: remote,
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
                : '${strings.deviceName(LinkRole.instructor)}: '
                      '${remote.isConnected ? strings.linkConnected : (_wifi != null ? strings.linkReconnecting : strings.linkLost)}',
            style: TextStyle(color: remote.isConnected && !remote.versionMismatch ? ecgColor : simColor),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: AppButton(strings.disconnect, _disconnect, key: const Key('disconnect'), minWidth: 0)),
              if (widget.onChangeRole != null)
                Expanded(child: AppButton(strings.changeRole, widget.onChangeRole, minWidth: 0)),
            ],
          ),
        ],
      ),
    ),
  );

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
                      devices: _devices(),
                      onClose: () => setState(() => _panelOpen = false),
                      onChangeRole: widget.onChangeRole,
                    ),
            ),
          ),
        if (_pairing != null)
          Positioned.fill(
            child: PairingScreen(
              key: ObjectKey(_pairing),
              flow: _pairing!,
              onConnected: _linked,
              onCancel: _stopPairing,
              onRetry: () {
                _stopPairing();
                _startPairing();
              },
            ),
          ),
        if (_choosingInstructor)
          Positioned.fill(
            child: WifiConnectScreen(
              discovery: widget.link.discovery(),
              onConnect: _connectWifi,
              onCancel: () => setState(() => _choosingInstructor = false),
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
  PairingFlow? _pairing;
  bool _linkUnsupported = false;

  /// Link to the patient monitor iPad, once paired (web, QR).
  InstructorLink? _monitorLink;

  /// Native app: the server devices connect to over Wi-Fi.
  late final WifiNet? _wifi = widget.link.wifi();
  InstructorHub? _hub;
  Discovery? _discovery;
  List<String> _addresses = const [];
  bool _serverFailed = false;

  @override
  void initState() {
    super.initState();
    if (_wifi != null) _startServer(_wifi);
  }

  Future<void> _startServer(WifiNet wifi) async {
    try {
      final server = await wifi.serve();
      final addresses = await wifi.localAddresses();
      if (!mounted) {
        await server.close();
        return;
      }
      setState(() {
        _hub = InstructorHub(_controller, server);
        _addresses = addresses;
      });
    } catch (e) {
      debugPrint('Link server failed: $e');
      if (mounted) setState(() => _serverFailed = true);
      return;
    }
    try {
      _discovery = widget.link.discovery();
      await _discovery?.advertise(strings.wifiTabletName, _hub!.server.port);
    } catch (e) {
      // Devices can still connect by typing the address.
      debugPrint('Bonjour advertising failed: $e');
    }
  }

  @override
  void dispose() {
    _hub?.dispose();
    _discovery?.stop();
    _pairing?.dispose();
    _disposeLink();
    _controller.dispose();
    _feed.dispose();
    super.dispose();
  }

  void _disposeLink() {
    final l = _monitorLink;
    _monitorLink = null;
    if (l != null) {
      l.transport.close();
      l.dispose();
    }
  }

  void _startPairing(LinkRole device) {
    _pairing?.dispose();
    final flow = widget.link.instructorFlow(device);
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
    _stopPairing(closeConnection: false);
    _disposeLink();
    setState(() => _monitorLink = InstructorLink(_controller, transport));
  }

  Widget _deviceRow(LinkRole role, {required bool available}) {
    final link = role == LinkRole.monitor ? _monitorLink : null;
    Widget row(String status, Color color, {bool canConnect = true}) => Row(
      children: [
        SizedBox(width: 140, child: Text(strings.deviceName(role), style: const TextStyle(fontSize: 14))),
        Expanded(
          child: Text(
            status,
            key: Key('linkStatus.${role.name}'),
            style: TextStyle(fontSize: 14, color: color),
          ),
        ),
        if (canConnect)
          AppButton(strings.connect, () => _startPairing(role), key: Key('connect.${role.name}'), minWidth: 100),
      ],
    );
    if (!available) return row(strings.comingLater, dimColor, canConnect: false);
    if (link == null) {
      return row(_linkUnsupported ? strings.pairingUnsupported : strings.linkNotConnected, dimColor);
    }
    return ListenableBuilder(
      listenable: link,
      builder: (_, _) {
        if (link.versionMismatch) return row(strings.versionMismatch, simColor);
        if (link.monitorConnected) return row(strings.linkConnected, ecgColor, canConnect: false);
        return row(link.isConnected ? strings.pairingConnecting : strings.linkLost, simColor);
      },
    );
  }

  /// Native app: devices connect by themselves; show this tablet's address
  /// and who is connected.
  Widget _wifiDevices() {
    Widget row(LinkRole role, String status, Color color) => Row(
      children: [
        SizedBox(width: 140, child: Text(strings.deviceName(role), style: const TextStyle(fontSize: 14))),
        Expanded(
          child: Text(
            status,
            key: Key('linkStatus.${role.name}'),
            style: TextStyle(fontSize: 14, color: color),
          ),
        ),
      ],
    );
    final hub = _hub;
    final address = _serverFailed
        ? strings.wifiServerFailed
        : _addresses.isEmpty
        ? strings.wifiNoAddress
        : strings.thisTablet(_addresses.join(', '));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(strings.devicesTitle, style: const TextStyle(color: dimColor, fontSize: 14)),
        Text(
          address,
          key: const Key('thisTablet'),
          style: TextStyle(fontSize: 16, color: _serverFailed ? simColor : const Color(0xFFFFFFFF)),
        ),
        if (hub == null)
          row(LinkRole.monitor, strings.linkNotConnected, dimColor)
        else
          ListenableBuilder(
            listenable: hub,
            builder: (_, _) {
              if (hub.versionMismatch) return row(LinkRole.monitor, strings.versionMismatch, simColor);
              return hub.monitorConnected
                  ? row(LinkRole.monitor, strings.linkConnected, ecgColor)
                  : row(LinkRole.monitor, strings.linkWaiting, dimColor);
            },
          ),
        row(LinkRole.ventilator, strings.comingLater, dimColor),
      ],
    );
  }

  Widget _devices() => _wifi != null
      ? _wifiDevices()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(strings.devicesTitle, style: const TextStyle(color: dimColor, fontSize: 14)),
            _deviceRow(LinkRole.monitor, available: true),
            _deviceRow(LinkRole.ventilator, available: false),
          ],
        );

  @override
  Widget build(BuildContext context) {
    final main = ColoredBox(
      color: bgColor,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MonitorScreen(controller: _controller, feed: _feed, browser: widget.browser),
          ),
          SizedBox(
            width: 560,
            child: SafeArea(
              left: false,
              child: InstructorPanel(
                key: const Key('instructorPanel'),
                controller: _controller,
                feed: _feed,
                showMirror: false,
                devices: _devices(),
                onChangeRole: widget.onChangeRole,
              ),
            ),
          ),
        ],
      ),
    );
    if (_pairing == null) return main;
    return Stack(
      children: [
        Positioned.fill(child: main),
        Positioned.fill(
          child: PairingScreen(
            key: ObjectKey(_pairing),
            flow: _pairing!,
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
