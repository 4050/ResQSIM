// Entry point for browser features. On the web this is the real bridge
// (browser.dart); in unit and widget tests on the Dart VM it is a no-op stub,
// so the whole UI can be tested without a browser.

export 'browser_stub.dart' if (dart.library.js_interop) 'browser.dart';
