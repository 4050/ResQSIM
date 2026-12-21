import 'package:flutter/widgets.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../platform/platform.dart';
import '../platform/qr.dart';
import '../ui/core/controls.dart';
import '../ui/core/display_style.dart';
import '../ui/instructor/instructor_home.dart';
import '../ui/monitor/monitor_home.dart';
import '../ui/ventilator/ventilator_screen.dart';
import 'role_select_screen.dart';
import 'role_view_model.dart';

export 'package:resqsim_network/resqsim_network.dart' show LinkFactories;
export '../ui/instructor/instructor_home.dart';
export '../ui/instructor/instructor_ventilator.dart' show ventSettingsSummary, ventReadingsSummary;
export '../ui/monitor/monitor_home.dart';
export 'role_select_screen.dart';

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
          clock: widget.clock,
          initialCode: _model.invitation,
          link: widget.link,
          onChangeRole: () => _model.choose(null),
        ),
        AppRole.ventilator => VentilatorHome(
          browser: widget.browser,
          clock: widget.clock,
          initialCode: _model.invitation,
          link: widget.link,
          onChangeRole: () => _model.choose(null),
        ),
        AppRole.instructor => InstructorHome(
          browser: widget.browser,
          link: widget.link,
          onChangeRole: () => _model.choose(null),
        ),
      },
    );
  }
}
