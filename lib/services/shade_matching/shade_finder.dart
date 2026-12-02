import 'dart:ui' show Color;

import 'package:cosmetix/core/colour/colour_difference.dart';
import 'package:cosmetix/core/colour/colour_science.dart';

/// A shade with a colour, as the finder sees it.
class ShadeRef {
  const ShadeRef({
    required this.productId,
    required this.brand,
    required this.title,
    required this.kind,
    required this.colour,
    required this.approximate,
  });

  final int productId;
  final String brand;

  /// The product and shade as the screen shows them.
  final String title;

  /// lips, blush, eyeshadow, foundation...: only the same kind is compared.
  final String kind;
  final Color colour;

  /// The colour is an estimate (not the manufacturer's value or a measured
  /// sample): every result built on it says so.
  final bool approximate;

  Lab get lab => ColourScience.fromRgb(
    (colour.r * 255).round(),
    (colour.g * 255).round(),
    (colour.b * 255).round(),
  );
}

class SimilarShade {
  const SimilarShade({
    required this.shade,
    required this.deltaE,
    required this.lightness,
    required this.hueShift,
    required this.approximate,
  });

  final ShadeRef shade;

  /// CIEDE2000 to the reference shade.
  final double deltaE;

  /// Lighter / darker / pinker / yellower than the REFERENCE shade.
  final Lightness lightness;
  final HueShift hueShift;

  /// True when either colour is an estimate.
  final bool approximate;
}

/// Smart Shade Finder: from a shade the person knows, the closest shades of
/// the same kind of other brands, by CIEDE2000 (Sharma et al. 2005). Only
/// shades with a colour are compared; nothing is guessed.
abstract final class ShadeFinder {
  /// Further than this the shade is not called similar at all (ΔE00).
  static const maxDeltaE = 10.0;

  static List<SimilarShade> similar(
    ShadeRef reference,
    Iterable<ShadeRef> pool, {
    int limit = 3,
    bool otherBrandsOnly = true,
  }) {
    final ref = reference.lab;
    final out = <SimilarShade>[];
    for (final s in pool) {
      if (s.productId == reference.productId || s.kind != reference.kind) {
        continue;
      }
      if (otherBrandsOnly && s.brand == reference.brand) continue;
      final lab = s.lab;
      final d = ColourScience.deltaE2000(ref, lab);
      if (d > maxDeltaE) continue;
      out.add(
        SimilarShade(
          shade: s,
          deltaE: d,
          lightness: ColourDifference.lightness(ref, lab),
          hueShift: ColourDifference.hueShift(ref, lab),
          approximate: s.approximate || reference.approximate,
        ),
      );
    }
    out.sort((a, b) => a.deltaE.compareTo(b.deltaE));
    return out.take(limit).toList();
  }
}
