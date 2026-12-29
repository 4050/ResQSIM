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
    _revision = controller.revision;
    _lung = controller.lung;
    _manual = controller.manualAlarms;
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
  late Lung _lung;
  late bool _paused;
  late int _session;
  late int _revision;
  bool _seen = false;
  bool _versionMismatch = false;
  VentStatusMessage? _status;
  Timer? _reportDeadline;
  bool _reportStale = false;
  bool get reportStale => _reportStale;

  // Reports arrive once per second even during pause and standby. Command
  // receipts do not tell us whether measurements are still being reported.
  void _expectReport() {
    if (!isConnected || _versionMismatch || _reportStale) return;
    _reportDeadline ??= Timer(const Duration(seconds: 3), () {
      _reportDeadline = null;
      _reportStale = true;
      _status = null;
      notifyListeners();
    });
  }

  void _clearReport() {
    _reportDeadline?.cancel();
    _reportDeadline = null;
    _reportStale = false;
    _status = null;
  }

  int _lastStatusSeq = -1;
  bool _taggedReports = false;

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

  SimulationSnapshot snapshot() => controller.snapshot();

  /// Last report from the ventilator, null until the first one.
  VentStatusMessage? get status => _status;

  late Set<VentAlarm> _manual;
  Set<VentAlarm> get manual => _manual;
  void toggleAlarm(VentAlarm alarm) {
    if (!VentAlarms.manualChoices.contains(alarm)) return;
    final next = {..._manual};
    if (!next.remove(alarm)) next.add(alarm);
    controller.setVentilatorControls(_lung, next);
  }

  void clearAlarms() => controller.setVentilatorControls(_lung, const {});

  void toggleFault(VentFault fault) {
    controller.setVentilatorControls(_lung.withFault(_lung.fault == fault ? null : fault), _manual);
  }

  void setLung(LungParam param, double value) {
    controller.setVentilatorControls(_lung.withValue(param, value.roundToDouble()), _manual);
  }

  void _onController() {
    if (controller.revision == _revision &&
        controller.paused == _paused &&
        controller.session == _session &&
        controller.lung == _lung &&
        identical(controller.manualAlarms, _manual)) {
      return;
    }
    _revision = controller.revision;
    _lung = controller.lung;
    _manual = controller.manualAlarms;
    _paused = controller.paused;
    if (_session != controller.session) {
      _clearReport();
      _expectReport();
    }
    _session = controller.session;
    _send();
    notifyListeners();
  }

  void _listen() {
    _subs = [
      _transport.messages.listen(_onMessage),
      _transport.connection.listen((up) {
        if (!up) delivery.reset();
        if (!up) _clearReport();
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
    _clearReport();
    _lastStatusSeq = -1;
    _taggedReports = false;
    _listen();
    notifyListeners();
  }

  void _greet() {
    _expectReport();
    _transport.send(HelloMessage(role: LinkRole.instructor, station: controller.stationId).encode());
    _send();
  }

  void _send() {
    if (!_transport.isConnected || _versionMismatch) return;
    delivery.sent(controller.session, _seq);
    _transport.send(
      LungMessage(
        station: controller.stationId,
        revision: _revision,
        elapsed: controller.elapsed,
        manual: _manual,
        seq: _seq++,
        lung: _lung,
        paused: _paused,
        session: _session,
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
    switch (msg) {
      case HelloMessage(:final role, :final isCompatible) when role == LinkRole.ventilator:
        _seen = true;
        _versionMismatch = !isCompatible;
        if (_versionMismatch) {
          _clearReport();
        } else {
          _expectReport();
        }
        notifyListeners();
        _send();
      case VentStatusMessage(:final seq) when seq > _lastStatusSeq && !_versionMismatch:
        if (!_transport.isConnected) return;
        if (msg.station != null && msg.station != controller.stationId) return;
        if (msg.session == null) {
          if (_taggedReports) return;
        } else {
          if (msg.session != _session) return;
          _taggedReports = true;
        }
        _lastStatusSeq = seq;
        _clearReport();
        _status = msg;
        _expectReport();
        notifyListeners();
      default:
    }
  }

  @override
  void dispose() {
    controller.removeListener(_onController);
    _reportDeadline?.cancel();
    delivery.dispose();
    _timer.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
