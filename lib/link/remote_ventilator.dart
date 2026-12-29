import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../engine/link_protocol.dart';
import '../state/ventilator_controller.dart';
import 'display_endpoint.dart';

/// Ventilator side of the link: applies the lung, pause and new session
/// sent by the instructor tablet to the local [controller] (the lung model
/// keeps running here), and reports the students' settings and the
/// measurements back.
class RemoteVentilator extends ChangeNotifier implements DisplayEndpoint {
  RemoteVentilator(this.controller, LinkTransport transport, {this.reportEvery = const Duration(seconds: 1)})
    : _transport = transport {
    controller.addListener(_onController);
    _listen();
    _timer = Timer.periodic(reportEvery, (_) => _report());
  }

  final VentilatorController controller;
  final Duration reportEvery;
  final _station = StationBinding();
  final _cursor = SnapshotCursor();
  Duration? get sessionElapsed => _cursor.elapsed;
  int? get appliedRevision => _cursor.revision;
  LinkTransport _transport;
  List<StreamSubscription<Object?>> _subs = [];
  late final Timer _timer;
  int _seq = 0;
  int _lastSeq = -1;
  int? _session;
  bool _versionMismatch = false;
  Object? _lastReported;

  @override
  LinkTransport get transport => _transport;
  @override
  bool get isConnected => _transport.isConnected;
  @override
  bool get versionMismatch => _versionMismatch;

  void _listen() {
    _subs = [
      _transport.messages.listen(_onMessage),
      _transport.connection.listen((up) {
        if (up) _sayHello();
        notifyListeners();
      }),
    ];
    if (_transport.isConnected) _sayHello();
  }

  /// Moves onto a new connection after reconnecting. The caller closes the
  /// old one.
  @override
  void attach(LinkTransport transport) {
    for (final s in _subs) {
      s.cancel();
    }
    _transport = transport;
    _station.attach();
    _lastSeq = -1;
    _lastReported = null;
    _versionMismatch = false;
    _listen();
    notifyListeners();
  }

  void _sayHello() {
    _transport.send(HelloMessage(station: _station.id, role: LinkRole.ventilator).encode());
    _report();
  }

  /// Settings changes go out at once; measurements with the next report.
  void _onController() {
    final key = (
      _reportSession,
      controller.active,
      controller.measurements,
      controller.standby,
      controller.alarms.manual,
    );
    if (key == _lastReported) return;
    _report();
  }

  // The greeting cannot claim a session from the previous connection.
  int? get _reportSession => _lastSeq < 0 ? null : _session;

  void _report() {
    if (!_transport.isConnected || (_station.id != null && _lastSeq < 0)) return;
    _lastReported = (
      _reportSession,
      controller.active,
      controller.measurements,
      controller.standby,
      controller.alarms.manual,
    );
    _transport.send(
      VentStatusMessage(
        station: _station.id,
        seq: _seq++,
        session: _reportSession,
        manual: controller.alarms.manual,
        standby: controller.standby,
        settings: controller.active,
        measurements: controller.measurements,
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
    switch (msg) {
      case HelloMessage(:final isCompatible, :final role):
        _versionMismatch = !isCompatible || role != LinkRole.instructor;
        if (!_versionMismatch && !_station.accept(msg.station, _transport)) return;
        notifyListeners();
      case LungMessage():
        // Sequence numbers restart only on a fresh transport.
        if (_versionMismatch || !_transport.isConnected || msg.seq <= _lastSeq) return;
        if (!_station.accept(msg.station, _transport)) return;
        final first = _lastSeq < 0;
        final previous = _session;
        if (!_cursor.accept(msg.session, msg.revision, msg.elapsed, sameStation: !first || _station.id != null)) return;
        _lastSeq = msg.seq;
        // Controller listeners can synchronously send a report during reset.
        _session = msg.session;
        controller.applyInstructorState(
          lung: msg.lung,
          manual: msg.manual,
          paused: msg.paused,
          newSession: previous != null && msg.session != previous,
        );
        // A first snapshot matching the defaults does not notify listeners.
        if (first || previous != _session) _onController();
        _transport.send(AppliedMessage(LinkRole.ventilator, msg.session, msg.seq).encode());
        notifyListeners();
      default:
    }
  }

  @override
  void dispose() {
    controller.removeListener(_onController);
    controller.setManualAlarms(const {});
    _timer.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
