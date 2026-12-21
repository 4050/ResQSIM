import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../../link/device_link.dart';

enum DeviceLinkStatus { mismatch, connected, connecting, recovering, waiting, lost }

class InstructorSessionViewModel extends ChangeNotifier {
  InstructorSessionViewModel(this._engine) : assert(_engine.host) {
    _engine.addListener(notifyListeners);
  }

  final NetworkEngine<DeviceLink> _engine;
  IPadStation? get station => _engine.station;
  CodePairing? get pairing => _engine.pairing;
  PairingRoom? get room => _engine.room;
  Map<LinkRole, DeviceLink> get links => _engine.links;
  Map<LinkRole, LinkKeeper> get keepers => _engine.keepers;
  ValueChanged<LinkTransport> get completePairing => _engine.completePairing;

  bool get hasVacancy => _engine.vacant.isNotEmpty;
  bool _unsupported = false;
  bool get unsupported => _unsupported;
  int _directAttempt = 0;
  LinkRole? _directRole;
  LinkRole? get directRole => _directRole;

  DeviceLinkStatus status(LinkRole role) {
    final link = links[role];
    if (link == null) return DeviceLinkStatus.lost;
    if (link.versionMismatch) return DeviceLinkStatus.mismatch;
    if (link.deviceConnected) return DeviceLinkStatus.connected;
    if (link.isConnected) return DeviceLinkStatus.connecting;
    final keeper = keepers[role];
    if (keeper == null || !keeper.reconnecting) return DeviceLinkStatus.lost;
    return keeper.recovering ? DeviceLinkStatus.recovering : DeviceLinkStatus.waiting;
  }

  void openRoom() {
    _unsupported = !_engine.openRoom();
    notifyListeners();
  }

  void closeRoom() {
    _engine.closeRoom();
    notifyListeners();
  }

  void begin(LinkRole role) {
    _unsupported = !_engine.begin(role);
    notifyListeners();
  }

  void cancel() {
    _engine.cancel();
    notifyListeners();
  }

  void retry() {
    final active = pairing;
    if (active != null) begin(active.peerRole);
  }

  void beginDirect(LinkRole role) {
    _engine.closeRoom();
    _directAttempt++;
    _directRole = role;
    notifyListeners();
  }

  void cancelDirect() {
    _directRole = null;
    notifyListeners();
  }

  // Capture the attempt when the QR screen receives its callback.
  ValueChanged<LinkTransport> get connectDirect {
    final attempt = _directAttempt;
    return (transport) => _completeDirect(attempt, transport);
  }

  void _completeDirect(int attempt, LinkTransport transport) {
    final role = _directRole;
    if (role == null || attempt != _directAttempt) {
      if (!links.values.any((link) => identical(link.transport, transport))) unawaited(transport.close());
      return;
    }
    _directRole = null;
    _engine.connect(role, transport);
  }

  void reconnect(LinkRole role) {
    final keeper = keepers[role];
    if (keeper == null) return;
    if (!keeper.recovering && room?.code == keeper.code) closeRoom();
    keeper.reconnect();
  }

  @override
  void dispose() {
    _directRole = null;
    _engine.removeListener(notifyListeners);
    _engine.dispose();
    super.dispose();
  }
}
