// QR code generation and recognition for pairing devices. Pure Dart, so
// it is unit-tested on the VM; the camera frames come from lib/platform/.

import 'dart:typed_data';

import 'package:qr/qr.dart';
import 'package:zxing2/qrcode.dart';

/// Dark/light modules of a QR code for [text], row by row. Medium error
/// correction tolerates glare on a glossy iPad screen.
List<List<bool>> qrModules(String text) {
  final image = QrImage(QrCode(payload: QrPayload.fromString(text), errorCorrectLevel: QrErrorCorrectLevel.medium));
  return [
    for (var r = 0; r < image.moduleCount; r++) [for (var c = 0; c < image.moduleCount; c++) image.isDark(r, c)],
  ];
}

/// Finds a QR code in a camera frame of [width] x [height] pixels in ARGB
/// format. Returns its text, or null when there is no readable code.
String? decodeQr(int width, int height, Int32List argb) {
  try {
    final source = RGBLuminanceSource(width, height, argb);
    final bitmap = BinaryBitmap(HybridBinarizer(source));
    return QRCodeReader().decode(bitmap).text;
  } on ReaderException {
    return null;
  } on ArgumentError {
    return null;
  }
}

/// Converts browser RGBA bytes (canvas ImageData) to ARGB pixels.
Int32List rgbaToArgb(Uint8List rgba) {
  final n = rgba.length ~/ 4;
  final out = Int32List(n);
  for (var i = 0, j = 0; i < n; i++, j += 4) {
    out[i] = (0xFF << 24) | (rgba[j] << 16) | (rgba[j + 1] << 8) | rgba[j + 2];
  }
  return out;
}
