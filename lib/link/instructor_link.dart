import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../engine/link_protocol.dart';
import '../state/patient_controller.dart';
import 'delivery_tracker.dart';
import 'device_link.dart';

/// Instructor side of the link: sends the patient state to the monitor on
/// every change and as a heartbeat, so a monitor that connects late or
/// misses a message catches up within [heartbeat].
class InstructorLink extends ChangeNotifier implements DeviceLink {
  InstructorLink(this.controller, LinkTransport transport, {this.heartbeat = const Duration(seconds: 1)})
    : _transport = transport {
    controller.addListener(_sendState);
    _listen();
    _timer = Timer.periodic(heartbeat, (_) => _sendState());
  }

  final PatientController controller;
  final Duration heartbeat;
  LinkTransport _transport;
  List<StreamSubscription<Object?>> _subs = [];

  @override
  LinkTransport get transport => _transport;

  void _listen() {
    _subs = [
      _transport.messages.listen(_onMessage),
      _transport.connection.listen((up) {
        if (!up) delivery.reset();
        if (up) _greet();
        notifyListeners();
      }),
    ];
    if (_transport.isConnected) _greet();
  }

  /// Moves onto a new connection after reconnecting. The monitor has to say
  /// hello again. The caller closes the old connection.
  @override
  void attach(LinkTransport transport) {
    for (final s in _subs) {
      s.cancel();
    }
    delivery.reset();
    _versionMismatch = false;
    _transport = transport;
    _monitorSeen = false;
    _listen();
    notifyListeners();
  }

  late final Timer _timer;
  int _seq = 0;
  @override
  final delivery = DeliveryTracker(LinkRole.monitor);
  bool _monitorSeen = false;
  bool _versionMismatch = false;

  @override
  bool get isConnected => _transport.isConnected;

  /// A monitor has said hello on this link.
  bool get monitorConnected => _transport.isConnected && _monitorSeen;

  @override
  bool get deviceConnected => monitorConnected;

  @override
  bool get versionMismatch => _versionMismatch;

  void _greet() {
    _transport.send(HelloMessage(role: LinkRole.instructor, station: controller.stationId).encode());
    _sendState();
  }

  void _sendState() {
    if (!_transport.isConnected || _versionMismatch) return;
    final state = controller.state;
    delivery.sent(state.session, _seq);
    _transport.send(
      StateMessage(
        station: controller.stationId,
        seq: _seq++,
        revision: state.sequence,
        vitals: state.vitals,
        paused: state.paused,
        elapsed: state.elapsed,
        session: state.session,
        capnoProfile: state.capnoProfile,
        faults: state.faults,
      ).encode(),
    );
  }

  void _onMessage(String text) {
    final LinkMessage msg;
    try {
      msg = LinkMessage.decode(text);
      if (msg is HelloMessage && msg.station != null && msg.station != controller.stationId) {
        unawaited(_transport.close());
        return;
      }
      if (msg is AppliedMessage) {
        if (_transport.isConnected && !_versionMismatch) delivery.accept(msg);
        return;
      }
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
    delivery.dispose();
    _timer.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
