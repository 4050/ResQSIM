import 'package:flutter/widgets.dart';

import 'link_factories.dart';
import 'platform/platform.dart';
import 'platform/qr.dart';
import 'ui/controls.dart';
import 'ui/display_style.dart';
import 'ui/instructor_home.dart';
import 'ui/monitor_home.dart';
import 'ui/role_select_screen.dart';
import 'ui/ventilator_screen.dart';

export 'link_factories.dart';
export 'ui/instructor_home.dart';
export 'ui/instructor_ventilator.dart' show ventSettingsSummary, ventReadingsSummary;
export 'ui/monitor_home.dart';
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
