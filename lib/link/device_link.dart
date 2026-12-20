import 'package:flutter/foundation.dart';

import 'delivery_tracker.dart';
import 'link_transport.dart';

/// What the instructor tablet needs to know about the link to one device
/// (monitor or ventilator) to show its row and reconnect it.
abstract interface class DeviceLink implements Listenable {
  DeliveryTracker get delivery;
  LinkTransport get transport;
  bool get isConnected;

  /// The device said hello on this link.
  bool get deviceConnected;
  bool get versionMismatch;

  /// Moves onto a new connection after reconnecting.
  void attach(LinkTransport transport);

  void dispose();
}
