import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import '../tool/profile_frames.dart' show summarize;

void main() {
  test('report p95 by stage and count frames exceeding both budgets only once', () {
    final frames = List.generate(20, (i) {
      final start = i * 20000;
      final build = i == 19 ? 18000 : 3000;
      final raster = i >= 18 ? 17000 : 5000;
      return FrameTiming(
        vsyncStart: start,
        buildStart: start,
        buildFinish: start + build,
        rasterStart: start + build,
        rasterFinish: start + build + raster,
        rasterFinishWallTime: start + build + raster,
      );
    });
    expect(
      summarize(frames, 10485760),
      'ResQSim frames=20 fps=50.0 build_p95_ms=3.00 raster_p95_ms=17.00 over_60hz_budget=2 rss_mib=10.0',
    );
  });
}
