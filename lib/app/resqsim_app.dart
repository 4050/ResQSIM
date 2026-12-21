import 'package:flutter/widgets.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../features/instructor/instructor_home.dart';
import '../features/monitor/monitor_home.dart';
import '../features/settings/role_select_screen.dart';
import '../features/settings/role_view_model.dart';
import '../features/ventilator/ventilator_screen.dart';
import '../platform/platform.dart';
import '../platform/qr.dart';
import 'role_dependencies.dart';
import '../shared/ui/controls.dart';
import '../shared/ui/display_style.dart';

export 'package:resqsim_network/resqsim_network.dart' show LinkFactories;

export '../features/instructor/instructor_home.dart';
export '../features/instructor/instructor_ventilator.dart' show ventSettingsSummary, ventReadingsSummary;
export '../features/monitor/monitor_home.dart';
export '../features/settings/role_select_screen.dart';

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
  late final _dependencies = RoleDependencies(link: widget.link, native: onIPad, clock: widget.clock);
  late final _model = RoleViewModel(widget.browser ?? Browser(), takeInvitation());

  @override
  void initState() {
    super.initState();
    _model.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DisplayStyle(
      monitorMode: _model.monitorMode,
      ventMode: _model.ventMode,
      selectVent: _model.selectVent,
      select: _model.selectMonitor,
      child: switch (_model.role) {
        null => RoleSelectScreen(onSelected: _model.choose, invitation: _model.invitation),
        AppRole.monitor => OneIpadHome(
          browser: widget.browser,
          clock: _dependencies.now,
          initialCode: _model.invitation,
          createSession: _dependencies.monitor,
          onChangeRole: () => _model.choose(null),
        ),
        AppRole.ventilator => VentilatorHome(
          browser: widget.browser,
          clock: _dependencies.now,
          initialCode: _model.invitation,
          createSession: _dependencies.ventilator,
          onChangeRole: () => _model.choose(null),
        ),
        AppRole.instructor => InstructorHome(
          browser: widget.browser,
          createSession: _dependencies.instructor,
          onChangeRole: () => _model.choose(null),
        ),
      },
    );
  }
}
