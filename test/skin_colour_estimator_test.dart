import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/core/face/face_geometry.dart';
import 'package:cosmetix/core/face/face_points.dart';
import 'package:cosmetix/core/face/face_zones.dart';
import 'package:cosmetix/core/face/mean_mesh.dart';
import 'package:cosmetix/services/photo_check/photo_pixels.dart';
import 'package:cosmetix/core/colour/colour_science.dart';
import 'package:cosmetix/services/skin_colour/skin_colour_estimator.dart';

/// The local skin colour estimate on synthetic photos whose true colour is
/// known (a flat skin colour, a lip colour, highlights, light from one side).
void main() {
  const w = 600, h = 800;
  final mesh = meanFace(const Offset(300, 420), 340);
  const est = SkinColourEstimator();

  PhotoPixels paint(int Function(int x, int y, int ch) colour) {
    final px = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        px[i] = colour(x, y, 0);
        px[i + 1] = colour(x, y, 1);
        px[i + 2] = colour(x, y, 2);
        px[i + 3] = 255;
      }
    }
    return PhotoPixels(w, h, px);
  }

  const skin = [214, 170, 140];

  test(
    'a flat skin colour is found in four zones, equal to the true colour',
    () {
      final photo = paint((x, y, c) => skin[c]);
      final r = est.estimate(photo, mesh);
      expect(r.reliable, isTrue, reason: '${r.issues}');
      expect(r.zones.map((z) => z.zone).toSet(), {
        FaceZone.forehead,
        FaceZone.cheekLeft,
        FaceZone.cheekRight,
        FaceZone.chin,
      });
      final truth = ColourScience.fromRgb(skin[0], skin[1], skin[2]);
      expect(ColourScience.deltaE2000(r.overall!, truth), lessThan(0.01));
    },
  );

  test('lips, eyes and highlights do not move the result', () {
    final zones = FaceZones.of(
      // the estimator's own geometry: same mesh, same image size
      _geometry(mesh, w, h),
    );
    var n = 0;
    final photo = paint((x, y, c) {
      final p = Offset(x.toDouble(), y.toDouble());
      // a red lip / dark eye colour everywhere that is not skin of a zone
      if (zones.inHole(p)) return const [150, 40, 60][c];
      // 1 pixel in 20 is a specular highlight
      if ((x * 31 + y * 17) % 20 == 0) {
        n++;
        return 252;
      }
      return skin[c];
    });
    expect(n, greaterThan(0));
    final r = est.estimate(photo, mesh);
    final truth = ColourScience.fromRgb(skin[0], skin[1], skin[2]);
    expect(ColourScience.deltaE2000(r.overall!, truth), lessThan(0.5));
  });

  test('light from one side is reported, not averaged away', () {
    final photo = paint(
      (x, y, c) => x < 300 ? (skin[c] * 1.0).round() : (skin[c] * 0.6).round(),
    );
    final r = est.estimate(photo, mesh);
    expect(r.issues, contains(SkinColourIssue.unevenLight));
    expect(r.reliable, isFalse);
  });

  test('a green or blue cast is reported', () {
    final photo = paint((x, y, c) => const [150, 190, 200][c]);
    final r = est.estimate(photo, mesh);
    expect(r.issues, contains(SkinColourIssue.colourCast));
  });

  test('a redder cheek is pointed out; an even face gives no hint', () {
    final even = est.estimate(paint((x, y, c) => skin[c]), mesh);
    expect(redderZones(even), isEmpty);
    // the person's right cheek is on the left of the picture
    final zones = FaceZones.of(_geometry(mesh, w, h));
    final photo = paint((x, y, c) {
      final p = Offset(x.toDouble(), y.toDouble());
      if (zones.zoneAt(p) == FaceZone.cheekRight) {
        return const [214, 150, 135][c]; // redder: higher a*
      }
      return skin[c];
    });
    final r = est.estimate(photo, mesh);
    expect(redderZones(r), [FaceZone.cheekRight]);
  });

  test('a red patch on part of a cheek is pointed out (85th percentile)', () {
    final zones = FaceZones.of(_geometry(mesh, w, h));
    // a patch over roughly a quarter of the person's left cheek
    final cheek = zones.polygon(FaceZone.cheekLeft);
    var cx = 0.0, cy = 0.0;
    for (final p in cheek) {
      cx += p.dx;
      cy += p.dy;
    }
    final centre = Offset(cx / cheek.length, cy / cheek.length);
    final photo = paint((x, y, c) {
      final p = Offset(x.toDouble(), y.toDouble());
      if ((p - centre).distance < 28 && zones.zoneAt(p) == FaceZone.cheekLeft) {
        return const [222, 150, 135][c];
      }
      return skin[c];
    });
    final r = est.estimate(photo, mesh);
    expect(redderZones(r), [FaceZone.cheekLeft]);
  });

  test('no face area in the picture: too few zones', () {
    final small = meanFace(const Offset(30, 30), 8); // a face of a few pixels
    final r = est.estimate(paint((x, y, c) => skin[c]), small);
    expect(r.issues, contains(SkinColourIssue.tooFewZones));
  });
}

FaceGeometry _geometry(List<Offset> mesh, int w, int h) =>
    FaceGeometry(FacePoints(mesh), imageSize: Size(w.toDouble(), h.toDouble()));
