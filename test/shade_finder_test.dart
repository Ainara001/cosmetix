import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/core/colour/colour_difference.dart';
import 'package:cosmetix/services/shade_matching/shade_finder.dart';

/// Smart Shade Finder on TEST shades (made-up colours).
void main() {
  ShadeRef s(
    int id,
    String brand,
    int argb, {
    String kind = 'lips',
    bool approx = false,
  }) => ShadeRef(
    productId: id,
    brand: brand,
    title: 'TEST $id',
    kind: kind,
    colour: Color(argb),
    approximate: approx,
  );

  final ref = s(1, 'A', 0xFFB03A48);

  test(
    'the closest shade of another brand comes first; same brand and kind rules',
    () {
      final r = ShadeFinder.similar(ref, [
        s(2, 'B', 0xFFB23C4A), // almost the same
        s(3, 'C', 0xFFA83045), // close
        s(4, 'A', 0xFFB03A48), // same brand: left out
        s(5, 'D', 0xFFB03A48, kind: 'blush'), // other kind: left out
        s(6, 'E', 0xFF3A6AB0), // far: not similar
      ]);
      expect(r.map((e) => e.shade.productId), [2, 3]);
      expect(r.first.deltaE, lessThan(1));
    },
  );

  test('lighter / darker and an estimate are said', () {
    final r = ShadeFinder.similar(ref, [
      s(2, 'B', 0xFFC8505E, approx: true),
      s(3, 'C', 0xFF8A2A38),
    ]);
    final by = {for (final e in r) e.shade.productId: e};
    expect(by[2]!.lightness, Lightness.lighter);
    expect(by[2]!.approximate, isTrue);
    expect(by[3]!.lightness, Lightness.darker);
    expect(by[3]!.approximate, isFalse);
  });

  test('nothing similar: an empty list, nothing guessed', () {
    expect(ShadeFinder.similar(ref, [s(2, 'B', 0xFF20A040)]), isEmpty);
  });
}
