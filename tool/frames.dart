/// The app with a line in the log every ten seconds on how long its frames took:
/// flutter build apk --release -t tool/frames.dart
library;

import 'dart:async';
import 'dart:ui';

import 'package:cricket/main.dart' as app;
import 'package:flutter/widgets.dart';

Future<void> main() async {
  await app.main();
  final build = <int>[], raster = <int>[];
  WidgetsBinding.instance.addTimingsCallback((List<FrameTiming> frames) {
    build.addAll([for (final f in frames) f.buildDuration.inMicroseconds]);
    raster.addAll([for (final f in frames) f.rasterDuration.inMicroseconds]);
  });
  Timer.periodic(const Duration(seconds: 10), (_) {
    String of(List<int> all) {
      all.sort();
      String at(double share) => (all[(share * (all.length - 1)).round()] / 1000).toStringAsFixed(1);
      return '50% ${at(.5)} 90% ${at(.9)} 99% ${at(.99)} most ${at(1)}, over 16.7 ms: ${all.where((t) => t > 16700).length}';
    }

    // ignore: avoid_print
    if (build.isNotEmpty) print('FRAMES ${build.length} | build ${of(build)} | raster ${of(raster)}');
    build.clear();
    raster.clear();
  });
}
