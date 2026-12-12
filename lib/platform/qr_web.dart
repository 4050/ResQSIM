import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../link/qr_payload.dart';

@JS('resqQr.matrix')
external JSString? _matrix(JSString payload);
@JS('resqQr.scan')
external JSPromise<JSString> _scan(JSString cancel, JSString title);
@JS('resqQr.stop')
external void stopScan();

String? qrMatrix(String payload) => _matrix(payload.toJS)?.toDart;
Future<String> scanQr(String cancel, String title) async => (await _scan(cancel.toJS, title.toJS).toDart).toDart;
String? takeInvitation() {
  final base = Uri.base;
  final code = readInvitation(base, base.toString());
  if (code != null) web.window.history.replaceState(null, '', base.removeFragment().toString());
  return code;
}
