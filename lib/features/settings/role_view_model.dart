import 'package:flutter/foundation.dart';

import '../../platform/platform.dart';

enum AppRole { monitor, ventilator, instructor }

class RoleViewModel extends ChangeNotifier {
  RoleViewModel(this._preferences, [this._invitation])
    : _ventMode = _preferences.ventMode,
      _monitorMode = _preferences.monitorMode;

  final Browser _preferences;
  AppRole? _role;
  String? _invitation;
  String _ventMode;
  String _monitorMode;

  AppRole? get role => _role;
  String? get invitation => _invitation;
  String get ventMode => _ventMode;
  String get monitorMode => _monitorMode;

  void choose(AppRole? role) {
    if (role == null || role == AppRole.instructor) _invitation = null;
    _role = role;
    notifyListeners();
  }

  void selectVent(String value) {
    _preferences.ventMode = value;
    _ventMode = value;
    notifyListeners();
  }

  void selectMonitor(String value) {
    // Keep the legacy inherited ventilator style when changing the monitor.
    _preferences.ventMode = _ventMode;
    _preferences.monitorMode = value;
    _monitorMode = value;
    notifyListeners();
  }
}
