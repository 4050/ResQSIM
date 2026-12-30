import 'package:flutter/foundation.dart';

import '../engine/patient.dart';

/// What the monitor screen needs to draw a patient: either the local model
/// ([PatientController]) or the state received from the instructor tablet
/// ([RemotePatient]).
abstract class PatientSource implements Listenable {
  CapnoProfile get capnoProfile;
  Set<SignalFault> get faults;
  int get session;
  VitalSigns get vitals;
  bool get paused;
  Duration get elapsed;

  /// Called once per frame by the monitor.
  void advance(Duration dt);
}
