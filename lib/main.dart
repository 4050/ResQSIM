import 'package:flutter/widgets.dart';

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
      // Navigator because the app has a single screen.
      builder: (context, _) => Overlay(
        initialEntries: [OverlayEntry(builder: (_) => OneIpadHome(browser: browser, clock: clock))],
      ),
    );
  }
}

/// One-iPad mode: the monitor fills the screen and the instructor panel is
/// hidden. A triple tap in the top-right corner opens the panel.
class OneIpadHome extends StatefulWidget {
  const OneIpadHome({super.key, this.browser, this.clock});

  final Browser? browser;
  final Duration Function()? clock;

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
              ),
            ),
          ),
      ],
    );
  }
}
