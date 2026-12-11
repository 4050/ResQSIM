import 'dart:async';

import 'package:flutter/foundation.dart';

import '../engine/link_protocol.dart';
import '../ui/patient_controller.dart';
import 'link_transport.dart';

/// Instructor side of the link: sends the patient state to the monitor on
/// every change and as a heartbeat, so a monitor that connects late or
/// misses a message catches up within [heartbeat].
class InstructorLink extends ChangeNotifier {
  InstructorLink(this.controller, this.transport, {this.heartbeat = const Duration(seconds: 1)}) {
    controller.addListener(_sendState);
    _subs = [
      transport.messages.listen(_onMessage),
      transport.connection.listen((up) {
        if (up) _greet();
        notifyListeners();
      }),
    ];
    _timer = Timer.periodic(heartbeat, (_) => _sendState());
    if (transport.isConnected) _greet();
  }

  final PatientController controller;
  final LinkTransport transport;
  final Duration heartbeat;
  late final List<StreamSubscription<Object?>> _subs;
  late final Timer _timer;
  int _seq = 0;
  bool _monitorSeen = false;
  bool _versionMismatch = false;

  bool get isConnected => transport.isConnected;

  /// A monitor has said hello on this link.
  bool get monitorConnected => transport.isConnected && _monitorSeen;

  bool get versionMismatch => _versionMismatch;

  void _greet() {
    transport.send(const HelloMessage(role: LinkRole.instructor).encode());
    _sendState();
  }

  void _sendState() {
    if (!transport.isConnected) return;
    transport.send(
      StateMessage(
        seq: _seq++,
        vitals: controller.vitals,
        paused: controller.paused,
        elapsed: controller.elapsed,
      ).encode(),
    );
  }

  void _onMessage(String text) {
    final LinkMessage msg;
    try {
      msg = LinkMessage.decode(text);
    } on FormatException catch (e) {
      debugPrint('Ignoring bad link message: ${e.message}');
      return;
    }
    if (msg case HelloMessage(:final role, :final isCompatible) when role == LinkRole.monitor) {
      _monitorSeen = true;
      _versionMismatch = !isCompatible;
      notifyListeners();
      _sendState(); // the monitor gets the current state at once
    }
  }

  @override
  void dispose() {
    controller.removeListener(_sendState);
    _timer.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
