// Run on a native device with flutter run --profile -t tool/profile_frames.dart.
import 'dart:io';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:resqsim/app/resqsim_app.dart';

void main() {
  final frames = <FrameTiming>[];
  WidgetsFlutterBinding.ensureInitialized().addTimingsCallback((batch) {
    for (final frame in batch) {
      frames.add(frame);
      if (frames.length == 600) {
        debugPrint(summarize(frames, ProcessInfo.currentRss));
        frames.clear();
      }
    }
  });
  runApp(const ResQSimApp());
}

String summarize(List<FrameTiming> frames, int rss) {
  final elapsed =
      frames.last.timestampInMicroseconds(FramePhase.vsyncStart) -
      frames.first.timestampInMicroseconds(FramePhase.vsyncStart);
  final fps = (frames.length - 1) * 1000000 / elapsed;
  final build = frames.map((f) => f.buildDuration.inMicroseconds).toList()..sort();
  final raster = frames.map((f) => f.rasterDuration.inMicroseconds).toList()..sort();
  final slow = frames.where((f) => f.buildDuration.inMicroseconds > 16667 || f.rasterDuration.inMicroseconds > 16667);
  String p95(List<int> values) => (values[(values.length * .95).ceil() - 1] / 1000).toStringAsFixed(2);
  return 'ResQSim frames=${frames.length} fps=${fps.toStringAsFixed(1)} '
      'build_p95_ms=${p95(build)} raster_p95_ms=${p95(raster)} '
      'over_60hz_budget=${slow.length} rss_mib=${(rss / 1048576).toStringAsFixed(1)}';
}
