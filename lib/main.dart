import 'package:flutter/widgets.dart';

import 'l10n/strings.dart';
import 'platform/platform.dart';
import 'ui/controls.dart';
import 'ui/instructor_panel.dart';
import 'ui/monitor_feed.dart';
import 'ui/monitor_screen.dart';
import 'ui/patient_controller.dart';
import 'ui/tap_counter.dart';

void main() {
  runApp(const ResQSimApp());
}

class ResQSimApp extends StatelessWidget {
  const ResQSimApp({super.key, this.browser, this.clock});

  /// Browser features; tests pass a stub.
  final Browser? browser;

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
        initialEntries: [OverlayEntry(builder: (_) => RoleHome(browser: browser, clock: clock))],
      ),
    );
  }
}

/// What this iPad is used as, chosen at launch.
enum AppRole { monitor, instructor }

/// Shows the role choice at launch, then the screen for that role.
class RoleHome extends StatefulWidget {
  const RoleHome({super.key, this.browser, this.clock});

  final Browser? browser;
  final Duration Function()? clock;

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
          onChangeRole: () => _choose(null),
        ),
      AppRole.instructor => InstructorHome(
          browser: widget.browser,
          onChangeRole: () => _choose(null),
        ),
    };
  }
}

/// Launch screen: two large choices.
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
                  Text(title,
                      style: TextStyle(color: color, fontSize: 36, fontWeight: FontWeight.w700)),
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
              Text(strings.simulationLabel,
                  style: const TextStyle(color: simColor, fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(strings.roleTitle,
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    choice(AppRole.monitor, strings.roleMonitor, strings.roleMonitorHint, ecgColor),
                    choice(AppRole.instructor, strings.roleInstructor, strings.roleInstructorHint,
                        accentColor),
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
  const OneIpadHome({super.key, this.browser, this.clock, this.onChangeRole});

  final Browser? browser;
  final Duration Function()? clock;
  final VoidCallback? onChangeRole;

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

  @override
  void dispose() {
    _controller.dispose();
    _feed.dispose();
    super.dispose();
  }

  void _cornerTap() {
    if (_taps.tap(_now())) setState(() => _panelOpen = true);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: MonitorScreen(controller: _controller, feed: _feed, browser: widget.browser)),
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
              child: InstructorPanel(
                controller: _controller,
                feed: _feed,
                onClose: () => setState(() => _panelOpen = false),
                onChangeRole: widget.onChangeRole,
              ),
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
  const InstructorHome({super.key, this.browser, this.onChangeRole});

  final Browser? browser;
  final VoidCallback? onChangeRole;

  @override
  State<InstructorHome> createState() => _InstructorHomeState();
}

class _InstructorHomeState extends State<InstructorHome> {
  final _controller = PatientController();
  final _feed = MonitorFeed();

  @override
  void dispose() {
    _controller.dispose();
    _feed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: bgColor,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: MonitorScreen(controller: _controller, feed: _feed, browser: widget.browser)),
          SizedBox(
            width: 560,
            child: SafeArea(
              left: false,
              child: InstructorPanel(
                key: const Key('instructorPanel'),
                controller: _controller,
                feed: _feed,
                showMirror: false,
                onChangeRole: widget.onChangeRole,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
