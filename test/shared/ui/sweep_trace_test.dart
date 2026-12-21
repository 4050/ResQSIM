import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/shared/ui/sweep_trace.dart';

Future<List<int>> pixels(void Function(Canvas, Size) paint, Size size) async {
  final r = PictureRecorder();
  paint(Canvas(r), size);
  final picture = r.endRecording();
  final image = await picture.toImage(size.width.ceil(), size.height.ceil());
  final data = await image.toByteData();
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  const color = Color(0xff77ff22);
  for (final length in [100, 1500]) {
    test(
      'Preserve pixels across wraps, resize and missed frames at length $length',
      () async {
        final b = SweepBuffer(length: length, min: -2, max: 60);
        addTearDown(b.dispose);
        final p = SweepPainter(b, color: color);

        expect(
          SweepPainter(b, color: color, eraseFraction: .2).shouldRepaint(p),
          isTrue,
        );
        var n = 0;
        for (final step in [
          0,
          1,
          1,
          5,
          length - 8,
          1,
          4,
          length + 5,
          0,
          2 * length + 1,
          length - 11,
          3,
        ]) {
          for (var k = 0; k < step; k++) {
            final v = n % 17 == 0
                ? 90.0
                : n % 23 == 0
                ? -10.0
                : (n * 7 % 53).toDouble();
            b.push(v);

            n++;
          }
          final size = step == 0 ? const Size(457, 83) : const Size(1024, 151);
          expect(
            listEquals(
              await pixels(p.paint, size),
              // Rebuild the entire path from the current samples as a reference.
              await pixels(SweepPainter(b, color: color).paint, size),
            ),
            isTrue,
            reason: 'sample $n',
          );
        }
      },
    );
  }
}
