// Wi-Fi link: WebSocket server and client on native iOS/Android (dart:io),
// nothing in the browser (the web build links by QR over WebRTC instead).

export 'wifi_stub.dart' if (dart.library.io) 'wifi_io.dart';
