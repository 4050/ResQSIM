import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../engine/link_protocol.dart';
import '../engine/patient.dart';
import '../state/patient_source.dart';
import 'display_endpoint.dart';

/// Monitor side of the link: shows the patient state sent by the instructor
/// tablet. Until the first state arrives it shows the default patient.
class RemotePatient extends ChangeNotifier implements PatientSource, DisplayEndpoint {
  RemotePatient(LinkTransport transport) : _transport = transport {
    _listen();
  }

  final _station = StationBinding();
  final _cursor = SnapshotCursor();
  int? get appliedRevision => _cursor.revision;
  LinkTransport _transport;
  List<StreamSubscription<Object?>> _subs = [];

  @override
  LinkTransport get transport => _transport;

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

  /// Moves onto a new connection after reconnecting, keeping the last
  /// state on screen until the instructor sends a fresh one. The caller
  /// closes the old connection.
  @override
  void attach(LinkTransport transport) {
    for (final s in _subs) {
      s.cancel();
    }
    _transport = transport;
    _station.attach();
    _lastSeq = -1;
    _versionMismatch = false;
    _listen();
    notifyListeners();
  }

  VitalSigns _vitals = VitalSigns.initial();
  bool _paused = false;
  @override
  int session = 0;
  @override
  CapnoProfile capnoProfile = CapnoProfile.normal;
  @override
  Set<SignalFault> faults = const {};
  int _lastSeq = -1;
  bool _versionMismatch = false;

  @override
  VitalSigns get vitals => _vitals;
  @override
  bool get paused => _paused;
  @override
  Duration get elapsed => _cursor.elapsed ?? Duration.zero;

  @override
  bool get isConnected => transport.isConnected;

  /// True once any state arrived from the instructor.
  bool get hasState => _lastSeq >= 0;

  /// The instructor runs an incompatible app version.
  @override
  bool get versionMismatch => _versionMismatch;

  /// Time runs on the instructor tablet; nothing to do here.
  @override
  void advance(Duration dt) {}

  void _sayHello() => transport.send(HelloMessage(station: _station.id, role: LinkRole.monitor).encode());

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
      case StateMessage():
        // Sequence numbers restart only on a fresh transport.
        if (_versionMismatch || !_transport.isConnected || msg.seq <= _lastSeq) return;
        if (!_station.accept(msg.station, _transport)) return;
        if (!_cursor.accept(msg.session, msg.revision, msg.elapsed, sameStation: hasState || _station.id != null)) {
          return;
        }
        _lastSeq = msg.seq;
        _vitals = msg.vitals;
        _paused = msg.paused;
        session = msg.session;
        capnoProfile = msg.capnoProfile;
        faults = msg.faults;
        _transport.send(AppliedMessage(LinkRole.monitor, msg.session, msg.seq).encode());
        notifyListeners();
      default: // ventilator messages are not for the monitor
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
