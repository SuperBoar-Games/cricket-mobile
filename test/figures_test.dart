/// How the 2D view of the match is drawn, and that it is quick enough for 60 pictures a second.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:cricket/ball_view.dart';
import 'package:cricket/figures.dart';
import 'package:cricket/kit.dart';
import 'package:cricket/places.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/turf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _window = Rect.fromLTWH(0, 0, 344, 280);

/// A whole field in the middle of everything, at [t] seconds.
Places _field(double t, {double wide = 150}) => Places(
  eye: (x: 0, y: 9, wide: wide),
  ball: (x: 20 * t, y: 10 * t, z: 5),
  way: [for (var i = 0; i < 16; i++) (x: i * t, y: i * t / 2, z: 5 * sin(i / 5))],
  people: [
    Someone('striker', Role.bat, 0.4, 1, turn: -pi / 2, act: Act.drive, part: t % 1),
    Someone('other', Role.bat, 2, 19, turn: pi, act: Act.run, part: t),
    Someone('bowler', Role.bowl, -1, 17, turn: pi, act: Act.bowl, part: t % 1),
    const Someone('keeper', Role.keep, 0, -10, act: Act.keep),
    const Someone('umpire', Role.umpire, 1, 23, turn: pi),
    const Someone('square', Role.umpire, 18, 0, turn: -pi / 2),
    for (var i = 0; i < 9; i++) Someone('f$i', Role.field, 40 * cos(i * 0.7), 9 + 40 * sin(i * 0.7), turn: i * 0.7, act: Act.run, part: t),
  ],
);

void main() {
  final light = Daylight(20.5, 0.2, false);
  final clothes = Wardrobe(jerseys['rhinos']!, jerseys['mantas']!, light, (_) => 4);

  ui.Image frame(double t, {double wide = 150}) {
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder), places = _field(t, wide: wide), view = Lens(_window, places.eye);
    paintPlay(canvas, view, places, clothes);
    paintBall(canvas, view, places, clothes);
    final picture = recorder.endRecording(), image = picture.toImageSync(344, 280);
    picture.dispose();
    return image;
  }

  test('people and ball are drawn within ten milliseconds, also on a busy machine', () {
    for (var i = 0; i < 200; i++) {
      frame(i / 60).dispose();
    }
    for (final wide in const [30.0, 150.0]) {
      final times = <int>[];
      for (var i = 0; i < 300; i++) {
        final watch = Stopwatch()..start();
        frame(i / 60, wide: wide).dispose();
        times.add(watch.elapsedMicroseconds);
      }
      times.sort();
      // ignore: avoid_print
      print('A picture $wide m wide: half of them within ${times[150]} µs, 95 of 100 within ${times[285]} µs');
      expect(times[150], lessThan(10000));
    }
  });

  test('two teams in nearly the same colour are told apart by the trim', () {
    final kit = jerseys['rhinos']!;
    final same = Wardrobe(kit, kit, light, (_) => 4);
    expect(same.shirts.$1, isNot(same.shirts.$2));
    expect(contrast(clothes.shirts.$1, clothes.shirts.$2), greaterThan(1.2));
  });

  test('a name stays whole inside the ground, wherever its player stands', () {
    final oval = Rect.fromLTWH(20, 10, 300, 245), a = oval.width / 2 + 0.01, b = oval.height / 2 + 0.01;
    for (var i = 0; i < 400; i++) {
      final at = oval.center + Offset(cos(i * 0.1), sin(i * 0.1)) * (i * 0.5);
      for (final size in const [Size(60, 21), Size(150, 28)]) {
        final sign = Words.beside(oval, at, size, 9) & size;
        for (final corner in [sign.topLeft, sign.topRight, sign.bottomLeft, sign.bottomRight]) {
          final from = corner - oval.center;
          expect(pow(from.dx / a, 2) + pow(from.dy / b, 2), lessThanOrEqualTo(1), reason: '$size at $at');
        }
      }
    }
  });

  test('a name never covers its player on a small ground', () {
    const oval = Rect.fromLTWH(0, 0, 156, 80);
    for (final at in const [Offset(78, 8), Offset(78, 72), Offset(20, 40), Offset(136, 40)]) {
      for (final size in const [Size(60, 21), Size(88, 21)]) {
        expect((Words.beside(oval, at, size, 7) & size).contains(at), isFalse, reason: '$size at $at');
      }
    }
  });

  test('people keep a size that can be seen, and what is high stands above its place', () {
    final near = Lens(_window, (x: 0, y: 8, wide: 30)), all = Lens(_window, (x: 0, y: 9, wide: 150));
    expect(all.person, greaterThan(18));
    expect(Lens(const Rect.fromLTWH(0, 0, 180, 130), all.eye).person, 12);
    expect(near.person, greaterThan(all.person));
    for (final view in [near, all]) {
      final heights = [
        for (final z in const [0.0, 1.0, 2.2, 10.0, 30.0]) view.on(0, 10, z).dy,
      ];
      expect(heights, orderedEquals([...heights]..sort((a, b) => b.compareTo(a))));
    }
  });
}
