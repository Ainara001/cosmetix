import 'package:cosmetix/repositories/foundation_shade_repository.dart';
import 'package:cosmetix/services/skin_colour/colour_science.dart';

/// What the person wants from a complexion product (all optional).
class ShadeNeed {
  const ShadeNeed({
    required this.skin,
    this.coverage,
    this.finish,
    this.budget = 0,
  });

  /// The skin colour estimated from the photo (CIELAB).
  final Lab skin;
  final String? coverage;
  final String? finish;

  /// Tenge; 0 = no limit. With a limit, a product without a confirmed price
  /// is left out (its price is not known).
  final int budget;
}

/// A shade with the product facts the matcher needs.
class ShadeCandidate {
  const ShadeCandidate({
    required this.productId,
    required this.productName,
    required this.price,
    required this.blacklisted,
    required this.info,
    required this.shade,
  });

  final int productId;
  final String productName;

  /// The lowest verified price; 0 = not confirmed.
  final int price;
  final bool blacklisted;
  final ComplexionInfo info;
  final FoundationShade shade;
}

enum Lightness { lighter, darker, close }

enum HueShift { pinker, yellower, close }

/// One proposal, with the numbers behind it and the reasons in words.
class ShadeMatch {
  const ShadeMatch({
    required this.candidate,
    required this.deltaE,
    required this.deltaL,
    required this.lightness,
    required this.hueShift,
    required this.measured,
    required this.coverageMatches,
    required this.finishMatches,
  });

  final ShadeCandidate candidate;

  /// CIEDE2000 between the skin and the shade.
  final double deltaE;

  /// L*(shade) - L*(skin).
  final double deltaL;
  final Lightness lightness;
  final HueShift hueShift;

  /// True for a measured swatch; false for a manufacturer swatch image.
  final bool measured;

  /// Null when the person or the source said nothing.
  final bool? coverageMatches;
  final bool? finishMatches;
}

class ShadeExclusion {
  const ShadeExclusion(this.candidate, this.reason);

  final ShadeCandidate candidate;

  /// Russian source string.
  final String reason;
}

class ShadeMatchResult {
  const ShadeMatchResult(this.matches, this.exclusions);

  final List<ShadeMatch> matches;
  final List<ShadeExclusion> exclusions;
}

/// Foundation Shade Matching: the colour comparison is a formula (CIEDE2000,
/// Sharma et al. 2005), not a language model and not the seasonal colour
/// type. Only shades with a colour can be compared; a shade without one is
/// listed as excluded, never guessed.
///
/// Order: colour difference first; a stated coverage / finish that differs
/// from the wish moves a shade down by [preferencePenalty] ΔE units (a soft
/// preference, never a filter). The thresholds of the words (lighter, pinker)
/// are engineering choices, written in docs/shade-matching.md.
abstract final class ShadeMatcher {
  /// |ΔL*| up to this is "close in lightness".
  static const lightnessClose = 2.0;

  /// |Δh| (degrees) up to this is "close in hue".
  static const hueClose = 3.0;

  static const preferencePenalty = 1.5;

  static ShadeMatchResult match(
    ShadeNeed need,
    Iterable<ShadeCandidate> candidates, {
    int limit = 5,
  }) {
    final out = <ShadeMatch>[];
    final excluded = <ShadeExclusion>[];
    for (final c in candidates) {
      if (c.blacklisted) {
        excluded.add(
          ShadeExclusion(
            c,
            'В составе есть компонент из вашего чёрного списка.',
          ),
        );
        continue;
      }
      if (need.budget > 0 && c.price <= 0) {
        excluded.add(ShadeExclusion(c, 'Цена не подтверждена.'));
        continue;
      }
      if (need.budget > 0 && c.price > need.budget) {
        excluded.add(ShadeExclusion(c, 'Дороже бюджета.'));
        continue;
      }
      final s = c.shade;
      if (s.labL == null || s.labA == null || s.labB == null) {
        excluded.add(
          ShadeExclusion(c, 'Цвет оттенка не измерен: сравнить не с чем.'),
        );
        continue;
      }
      final lab = Lab(s.labL!, s.labA!, s.labB!);
      final dL = lab.l - need.skin.l;
      var dh = lab.hue - need.skin.hue;
      if (dh > 180) dh -= 360;
      if (dh < -180) dh += 360;
      bool? same(String? want, String? stated) =>
          want == null || stated == null ? null : want == stated;
      out.add(
        ShadeMatch(
          candidate: c,
          deltaE: ColourScience.deltaE2000(need.skin, lab),
          deltaL: dL,
          lightness: dL > lightnessClose
              ? Lightness.lighter
              : dL < -lightnessClose
              ? Lightness.darker
              : Lightness.close,
          // a smaller hue angle is closer to red (0°), a larger one to yellow
          hueShift: dh < -hueClose
              ? HueShift.pinker
              : dh > hueClose
              ? HueShift.yellower
              : HueShift.close,
          measured: s.isMeasured,
          coverageMatches: same(need.coverage, c.info.coverage),
          finishMatches: same(need.finish, c.info.finish),
        ),
      );
    }
    double rank(ShadeMatch m) =>
        m.deltaE +
        (m.coverageMatches == false ? preferencePenalty : 0) +
        (m.finishMatches == false ? preferencePenalty : 0);
    out.sort((a, b) => rank(a).compareTo(rank(b)));
    return ShadeMatchResult(out.take(limit).toList(), excluded);
  }

  /// The colour difference in words (Russian source strings). Bands of ΔE00
  /// commonly used in colour practice; NOT a probability that it suits.
  static String closeness(double deltaE) {
    if (deltaE < 2) return 'Очень близко к оценке цвета вашей кожи';
    if (deltaE < 5) return 'Близко, разница заметна вблизи';
    if (deltaE < 10) return 'Заметно отличается';
    return 'Сильно отличается';
  }
}
