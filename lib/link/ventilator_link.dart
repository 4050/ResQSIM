import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../engine/link_protocol.dart';
import '../engine/simulation_session.dart';
import '../engine/vent_alarms.dart';
import '../engine/ventilator.dart';
import '../state/patient_controller.dart';
import 'delivery_tracker.dart';
import 'device_link.dart';

/// Instructor side of the link to the ventilator iPad. The instructor sets
/// the simulated lung here; pause and new session follow the patient
/// [controller], so one Pause stops the whole scenario. The ventilator's
/// settings and measurements come back in [status].
class VentilatorLink extends ChangeNotifier implements DeviceLink {
  VentilatorLink(this.controller, LinkTransport transport, {this.heartbeat = const Duration(seconds: 1)})
    : _transport = transport {
    controller.addListener(_onController);
    _paused = controller.paused;
    _session = controller.session;
    _listen();
    _timer = Timer.periodic(heartbeat, (_) => _send());
  }

  final PatientController controller;
  final Duration heartbeat;
  LinkTransport _transport;
  List<StreamSubscription<Object?>> _subs = [];
  late final Timer _timer;
  int _seq = 0;
  @override
  final delivery = DeliveryTracker(LinkRole.ventilator);
  Lung _lung = Lung.initial();
  late bool _paused;
  late int _session;
  bool _seen = false;
  bool _versionMismatch = false;
  VentStatusMessage? _status;
  int _lastStatusSeq = -1;

  @override
  LinkTransport get transport => _transport;
  @override
  bool get isConnected => _transport.isConnected;

  /// The ventilator has said hello on this link.
  bool get ventilatorConnected => _transport.isConnected && _seen;

  @override
  bool get deviceConnected => ventilatorConnected;
  @override
  bool get versionMismatch => _versionMismatch;

  /// The lung the ventilator simulates.
  Lung get lung => _lung;

  SimulationSnapshot snapshot() => controller.snapshot(lung: _lung, manualAlarms: _manual);

  /// Last report from the ventilator, null until the first one.
  VentStatusMessage? get status => _status;

  Set<VentAlarm> _manual = const {};
  Set<VentAlarm> get manual => _manual;
  void toggleAlarm(VentAlarm alarm) {
    if (!VentAlarms.manualChoices.contains(alarm)) return;
    final next = {..._manual};
    if (!next.remove(alarm)) next.add(alarm);
    _manual = Set.unmodifiable(next);
    _send();
    notifyListeners();
  }

  void clearAlarms() {
    _manual = const {};
    _send();
    notifyListeners();
  }

  void toggleFault(VentFault fault) {
    _lung = _lung.withFault(_lung.fault == fault ? null : fault);
    _send();
    notifyListeners();
  }

  void setLung(LungParam param, double value) {
    final next = _lung.withValue(param, value.roundToDouble());
    if (next == _lung) return;
    _lung = next;
    _send();
    notifyListeners();
  }

  void _onController() {
    if (controller.paused == _paused && controller.session == _session) return;
    if (controller.session != _session) {
      _lung = Lung.initial();
      _manual = const {};
    }
    _paused = controller.paused;
    _session = controller.session;
    _send();
    notifyListeners();
  }

  void _listen() {
    _subs = [
      _transport.messages.listen(_onMessage),
      _transport.connection.listen((up) {
        if (!up) delivery.reset();
        if (!up) _status = null;
        if (up) _greet();
        notifyListeners();
      }),
    ];
    if (_transport.isConnected) _greet();
  }

  /// Moves onto a new connection after reconnecting. The caller closes the
  /// old one.
  @override
  void attach(LinkTransport transport) {
    for (final s in _subs) {
      s.cancel();
    }
    delivery.reset();
    _versionMismatch = false;
    _transport = transport;
    _seen = false;
    _status = null;
    _lastStatusSeq = -1;
    _listen();
    notifyListeners();
  }

  void _greet() {
    _transport.send(const HelloMessage(role: LinkRole.instructor).encode());
    _send();
  }

  void _send() {
    if (!_transport.isConnected || _versionMismatch) return;
    delivery.sent(controller.session, _seq);
    _transport.send(
      LungMessage(manual: _manual, seq: _seq++, lung: _lung, paused: _paused, session: _session).encode(),
    );
  }

  void _onMessage(String text) {
    final LinkMessage msg;
    try {
      msg = LinkMessage.decode(text);
      if (msg is AppliedMessage) {
        if (_transport.isConnected && !_versionMismatch) delivery.accept(msg);
        return;
      }
    } on FormatException catch (e) {
      debugPrint('Ignoring bad link message: ${e.message}');
      return;
    }
    switch (msg) {
      case HelloMessage(:final role, :final isCompatible) when role == LinkRole.ventilator:
        _seen = true;
        _versionMismatch = !isCompatible;
        notifyListeners();
        _send();
      case VentStatusMessage(:final seq) when seq > _lastStatusSeq && !_versionMismatch:
        _lastStatusSeq = seq;
        _status = msg;
        notifyListeners();
      default:
    }
  }

  @override
  void dispose() {
    controller.removeListener(_onController);
    delivery.dispose();
    _timer.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
