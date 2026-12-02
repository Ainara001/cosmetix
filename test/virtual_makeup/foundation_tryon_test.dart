import 'dart:math' as math;
import 'dart:ui' show Color, Offset;

import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/features/virtual_makeup/domain/makeup_look.dart';
import 'package:cosmetix/features/virtual_makeup/engine/color_math.dart';
import 'package:cosmetix/features/virtual_makeup/engine/makeup_backend.dart';
import 'package:cosmetix/features/virtual_makeup/engine/pigment_backend.dart';
import 'package:cosmetix/features/virtual_makeup/engine/rgba_image.dart';

import 'synthetic_face.dart';

/// The foundation layer on the synthetic face (a TEST picture with known red
/// dots, a scar and a red patch): it goes only on skin, moves the skin towards
/// the tone, keeps the texture and evens colour only partly.
void main() {
  const backend = PigmentBackend();
  const off = ZoneLook(color: Color(0xFF000000), enabled: false);
  const tone = Color(0xFFC89A78);
  final synthetic = SyntheticFace.build();
  final face = PreparedFace.from(synthetic.image, synthetic.points);

  RgbaImage render({double k = 1, double? opacity, bool lips = false}) =>
      backend.renderSync(
        MakeupRequest(
          face: face,
          look: MakeupLook(
            foundation: ZoneLook(color: tone, intensity: k, opacity: opacity),
            lips: lips ? const ZoneLook(color: Color(0xFFB03A48)) : off,
            eyeshadow: off,
            blush: off,
          ),
        ),
      );

  Lab at(RgbaImage i, Offset p) {
    final o = (p.dy.round() * i.width + p.dx.round()) * 4;
    return ColorMath.rgbToLab(i.pixels[o], i.pixels[o + 1], i.pixels[o + 2]);
  }

  test('the default look has the foundation off: old looks are unchanged', () {
    expect(const MakeupLook().foundation.active, isFalse);
    expect(MakeupZone.values.first, MakeupZone.foundation);
  });

  test('outside the skin (background, eyes, lips) nothing changes', () {
    final out = render();
    final mask = face.maskOf(MakeupZone.foundation);
    expect(mask.isEmpty, isFalse);
    var changedOutside = 0;
    final w = out.width;
    for (var y = 0; y < out.height; y++) {
      for (var x = 0; x < w; x++) {
        if (mask.at(x, y) > 0) continue;
        final o = (y * w + x) * 4;
        for (var c = 0; c < 3; c++) {
          if (out.pixels[o + c] != synthetic.image.pixels[o + c]) {
            changedOutside++;
          }
        }
      }
    }
    expect(changedOutside, 0);
  });

  test('the skin moves towards the tone; more coverage moves it further', () {
    final cheek = Offset.lerp(synthetic.points[50], synthetic.points[280], 0)!;
    final before = at(synthetic.image, cheek);
    final toneLab = ColorMath.rgbToLab(
      (tone.r * 255).round(),
      (tone.g * 255).round(),
      (tone.b * 255).round(),
    );
    double dist(Lab x) => math.sqrt(
      math.pow(x.l - toneLab.l, 2) +
          math.pow(x.a - toneLab.a, 2) +
          math.pow(x.b - toneLab.b, 2),
    );
    final sheer = at(render(opacity: 0.3), cheek);
    final full = at(render(opacity: 0.8), cheek);
    expect(dist(sheer), lessThan(dist(before)));
    expect(dist(full), lessThan(dist(sheer)));
  });

  test('texture stays: a red dot is still darker and redder than its skin', () {
    final out = render(opacity: 0.8);
    final dot = synthetic.dots.firstWhere(
      (d) =>
          face.maskOf(MakeupZone.foundation).at(d.dx.round(), d.dy.round()) >
          0.9,
    );
    final skin = dot + const Offset(10, 0);
    final dBefore = at(synthetic.image, dot).a - at(synthetic.image, skin).a;
    final dAfter = at(out, dot).a - at(out, skin).a;
    // the colour difference is reduced (coverage evens colour) but not gone
    expect(dAfter, greaterThan(0.2 * dBefore));
    expect(dAfter, lessThan(dBefore));
    final lBefore = at(synthetic.image, skin).l - at(synthetic.image, dot).l;
    final lAfter = at(out, skin).l - at(out, dot).l;
    expect(
      lAfter,
      greaterThan(0.6 * lBefore),
      reason: 'lightness texture kept',
    );
  });

  test('the foundation goes first: the lipstick still lands on the lips', () {
    final withLips = render(lips: true);
    final lipsOnly = backend.renderSync(
      MakeupRequest(
        face: face,
        look: const MakeupLook(
          lips: ZoneLook(color: Color(0xFFB03A48)),
          eyeshadow: off,
          blush: off,
        ),
      ),
    );
    final mouth = Offset.lerp(synthetic.points[13], synthetic.points[14], 0.5)!;
    final centre = Offset.lerp(mouth, synthetic.points[0], 0.5)!;
    final a = at(withLips, centre), b = at(lipsOnly, centre);
    expect(
      (a.l - b.l).abs() + (a.a - b.a).abs() + (a.b - b.b).abs(),
      lessThan(1),
    );
  });
}

