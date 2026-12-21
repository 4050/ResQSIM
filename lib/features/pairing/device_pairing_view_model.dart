import 'package:flutter/foundation.dart';
import 'package:resqsim_network/resqsim_network.dart';

/// Owns the network session of a monitor or ventilator screen.
class DevicePairingViewModel<T extends NetworkEndpoint> extends ChangeNotifier {
  DevicePairingViewModel(this._engine, {required bool native, String? invitation})
    : assert(!_engine.host),
      _initialCode = native ? null : invitation {
    _engine.addListener(notifyListeners);
    _engine.start(native: native, invitation: _initialCode != null);
    _unsupported = _initialCode != null && pairing == null;
  }

  final NetworkEngine<T> _engine;
  String? _initialCode;
  bool _unsupported = false;

  String? get initialCode => _initialCode;
  bool get unsupported => _unsupported;
  T? get remote => _engine.links[_engine.role];
  LinkKeeper? get keeper => _engine.keepers[_engine.role];
  IPadStation? get station => _engine.station;
  CodePairing? get pairing => _engine.pairing;
  ValueChanged<LinkTransport> get complete => _engine.completePairing;

  void begin({bool station = false}) {
    _initialCode = null;
    _unsupported = !_engine.begin(_engine.role, reverse: station);
    notifyListeners();
  }

  void retry() {
    final active = pairing;
    if (active != null) begin(station: active.reverse);
  }

  void cancel() {
    _engine.cancel();
    _initialCode = null;
    _unsupported = false;
    notifyListeners();
  }

  void disconnect() => _engine.disconnect(_engine.role);

  @override
  void dispose() {
    _engine.removeListener(notifyListeners);
    _engine.dispose();
    super.dispose();
  }
}
