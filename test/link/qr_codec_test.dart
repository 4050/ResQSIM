import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/link/qr_codec.dart';

/// Renders modules into an ARGB frame like a camera would see a screen:
/// [scale] pixels per module, a white quiet zone and a grey background.
(int, int, Int32List) _render(List<List<bool>> m, {int scale = 6, int margin = 40}) {
  final size = m.length * scale + margin * 2;
  final px = Int32List(size * size)..fillRange(0, size * size, 0xFFB0B0B0);
  const white = 0xFFFFFFFF;
  const black = 0xFF000000;
  final quiet = 4 * scale;
  for (var y = margin - quiet; y < size - margin + quiet; y++) {
    for (var x = margin - quiet; x < size - margin + quiet; x++) {
      px[y * size + x] = white;
    }
  }
  for (var r = 0; r < m.length; r++) {
    for (var c = 0; c < m.length; c++) {
      if (!m[r][c]) continue;
      for (var dy = 0; dy < scale; dy++) {
        for (var dx = 0; dx < scale; dx++) {
          px[(margin + r * scale + dy) * size + margin + c * scale + dx] = black;
        }
      }
    }
  }
  return (size, size, px);
}

void main() {
  const code =
      'RQS1|o|monitor|Xy3k|asd88fgpdd777uzjYhagZg7J|'
      'e4vwZV944lE7rG_zP0YbNdy4X2QaJMJD8KFY0KEsGQg|192.168.1.23:51234,'
      '3f9c2a1e-6b2d-4c11-9e1a-2f1c0b7d1a22.local:51235';

  test('generated QR is square and small enough to read from across a table', () {
    final m = qrModules(code);
    expect(m.length, m.first.length);
    expect(m.length, lessThanOrEqualTo(57)); // version 10 or below
  });

  test('a generated code is recognised in a frame', () {
    final (w, h, px) = _render(qrModules(code));
    expect(decodeQr(w, h, px), code);
  });

  test('a frame without a code gives null', () {
    final px = Int32List(200 * 200)..fillRange(0, 200 * 200, 0xFF808080);
    expect(decodeQr(200, 200, px), isNull);
  });

  test('RGBA bytes convert to ARGB pixels', () {
    final argb = rgbaToArgb(Uint8List.fromList([1, 2, 3, 255, 255, 0, 128, 255]));
    expect(argb[0] & 0xFFFFFFFF, 0xFF010203);
    expect(argb[1] & 0xFFFFFFFF, 0xFFFF0080);
  });
}
