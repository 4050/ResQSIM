// Device-to-device link: WebRTC and camera in the browser, nothing on the
// Dart VM (tests use LoopbackTransport instead).

export 'link_stub.dart' if (dart.library.js_interop) 'link_web.dart';
