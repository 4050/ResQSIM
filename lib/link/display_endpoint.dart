import 'package:resqsim_network/resqsim_network.dart';

abstract interface class DisplayEndpoint implements NetworkEndpoint {
  bool get isConnected;
  bool get versionMismatch;
}
