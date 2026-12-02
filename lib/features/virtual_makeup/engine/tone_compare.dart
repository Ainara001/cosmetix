import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:cosmetix/core/colour/colour_difference.dart';
import 'package:cosmetix/core/colour/colour_science.dart';

import '../domain/makeup_look.dart';
import 'makeup_backend.dart';
import 'polygon_raster.dart';
import 'rgba_image.dart';

/// One tone to compare: a colour and, when it is a catalog shade, its product.
class ToneOption {
  const ToneOption({
    required this.colour,
    required this.label,
    this.productId,
    this.shadeCode,
  });

  final Color colour;

  /// Russian source name of a swatch, or the product and shade.
  final String label;
  final int? productId;
  final String? shadeCode;

  bool get isProduct => productId != null;

  @override
  bool operator ==(Object other) =>
      other is ToneOption &&
      other.colour.toARGB32() == colour.toARGB32() &&
      other.productId == productId &&
      other.shadeCode == shadeCode;

  @override
  int get hashCode => Object.hash(colour.toARGB32(), productId, shadeCode);
}

/// How the face skin of a rendered tone differs from the same skin on the
/// original photo: the median CIELAB of the foundation zone before and after.
class ToneDifference {
  const ToneDifference({
    required this.before,
    required this.after,
    required this.deltaE,
    required this.lightness,
    required this.hueShift,
  });

  final Lab before;
  final Lab after;

  /// CIEDE2000 between the skin before and after.
  final double deltaE;
  final Lightness lightness;
  final HueShift hueShift;
}

/// Compares up to [maxOptions] tones on ONE photo with the SAME intensity and
/// coverage, so the only difference between the results is the tone.
abstract final class ToneCompare {
  static const maxOptions = 3;

  /// The look with the foundation set to [option] at the intensity and
  /// coverage of [base].foundation (switched on); other zones as in [base].
  static MakeupLook lookFor(MakeupLook base, ToneOption option) =>
      base.withZone(
        MakeupZone.foundation,
        base.foundation.copyWith(color: option.colour, enabled: true),
      );

  static ToneDifference difference(PreparedFace face, RgbaImage rendered) {
    final mask = face.maskOf(MakeupZone.foundation);
    final before = _median(face.image, mask);
    final after = _median(rendered, mask);
    return ToneDifference(
      before: before,
      after: after,
      deltaE: ColourScience.deltaE2000(before, after),
      lightness: ColourDifference.lightness(before, after),
      hueShift: ColourDifference.hueShift(before, after),
    );
  }

  /// Median L*, a*, b* of the pixels well inside the mask (on a grid).
  static Lab _median(RgbaImage img, MaskPatch m) {
    if (m.isEmpty) return const Lab(0, 0, 0);
    final step = math.max(1, (math.sqrt(m.width * m.height / 4000)).floor());
    final l = <double>[], a = <double>[], b = <double>[];
    for (var py = 0; py < m.height; py += step) {
      for (var px = 0; px < m.width; px += step) {
        if (m.data[py * m.width + px] < 0.9) continue;
        final x = m.x0 + px, y = m.y0 + py;
        if (x < 0 || y < 0 || x >= img.width || y >= img.height) continue;
        final o = (y * img.width + x) * 4;
        final c = ColourScience.fromRgb(
          img.pixels[o],
          img.pixels[o + 1],
          img.pixels[o + 2],
        );
        l.add(c.l);
        a.add(c.a);
        b.add(c.b);
      }
    }
    if (l.isEmpty) return const Lab(0, 0, 0);
    double med(List<double> v) {
      v.sort();
      final n = v.length;
      return n.isOdd ? v[n ~/ 2] : (v[n ~/ 2 - 1] + v[n ~/ 2]) / 2;
    }

    return Lab(med(l), med(a), med(b));
  }
}
