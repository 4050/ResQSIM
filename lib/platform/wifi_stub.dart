import '../link/wifi.dart';

/// No sockets in the browser.
WifiNet? createWifiNet() => null;

/// No Bonjour in the browser.
Discovery? createDiscovery() => null;
