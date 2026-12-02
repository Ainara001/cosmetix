import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/services/skin_colour/colour_science.dart';

/// The colour maths checked against published reference values.
void main() {
  group('CIEDE2000 against the test data of Sharma, Wu, Dalal (2005)', () {
    // (L1, a1, b1, L2, a2, b2, ΔE00) — pairs of the published table
    const pairs = [
      (50.0, 2.6772, -79.7751, 50.0, 0.0, -82.7485, 2.0425),
      (50.0, 3.1571, -77.2803, 50.0, 0.0, -82.7485, 2.8615),
      (50.0, 2.8361, -74.0200, 50.0, 0.0, -82.7485, 3.4412),
      (50.0, -1.3802, -84.2814, 50.0, 0.0, -82.7485, 1.0000),
      (50.0, -1.1848, -84.8006, 50.0, 0.0, -82.7485, 1.0000),
      (50.0, -0.9009, -85.5211, 50.0, 0.0, -82.7485, 1.0000),
      (50.0, 0.0, 0.0, 50.0, -1.0, 2.0, 2.3669),
      (50.0, -1.0, 2.0, 50.0, 0.0, 0.0, 2.3669),
      (50.0, 2.5, 0.0, 73.0, 25.0, -18.0, 27.1492),
      (50.0, 2.5, 0.0, 61.0, -5.0, 29.0, 22.8977),
      (50.0, 2.5, 0.0, 56.0, -27.0, -3.0, 31.9030),
      (50.0, 2.5, 0.0, 58.0, 24.0, 15.0, 19.4535),
    ];
    for (final (l1, a1, b1, l2, a2, b2, want) in pairs) {
      test('($l1, $a1, $b1) vs ($l2, $a2, $b2) = $want', () {
        final d = ColourScience.deltaE2000(Lab(l1, a1, b1), Lab(l2, a2, b2));
        expect(d, closeTo(want, 1e-4));
      });
    }

    test('is symmetric and zero for the same colour', () {
      const x = Lab(65, 12, 18), y = Lab(70, 9, 22);
      expect(ColourScience.deltaE2000(x, x), 0);
      expect(
        ColourScience.deltaE2000(x, y),
        closeTo(ColourScience.deltaE2000(y, x), 1e-9),
      );
    });
  });

  group('sRGB to CIELAB (D65)', () {
    test('white, black and pure red', () {
      final w = ColourScience.fromRgb(255, 255, 255);
      expect(w.l, closeTo(100, 0.01));
      expect(w.a, closeTo(0, 0.01));
      expect(w.b, closeTo(0, 0.01));
      final k = ColourScience.fromRgb(0, 0, 0);
      expect(k.l, closeTo(0, 1e-9));
      final r = ColourScience.fromRgb(255, 0, 0);
      expect(r.l, closeTo(53.24, 0.02));
      expect(r.a, closeTo(80.09, 0.05));
      expect(r.b, closeTo(67.20, 0.05));
    });
  });

  group('ITA° and its categories', () {
    test('the formula and the Del Bino bounds', () {
      expect(const Lab(50, 10, 20).ita, closeTo(0, 1e-9));
      expect(const Lab(70, 8, 20).ita, closeTo(45, 1e-9));
      expect(itaCategory(60), ItaCategory.veryLight);
      expect(itaCategory(45), ItaCategory.light);
      expect(itaCategory(30), ItaCategory.intermediate);
      expect(itaCategory(15), ItaCategory.tan);
      expect(itaCategory(0), ItaCategory.brown);
      expect(itaCategory(-40), ItaCategory.dark);
    });

    test('hue angle and chroma', () {
      expect(const Lab(60, 0, 20).hue, closeTo(90, 1e-9));
      expect(const Lab(60, 3, 4).chroma, closeTo(5, 1e-9));
    });
  });
}
