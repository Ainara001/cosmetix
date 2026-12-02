import 'dart:math' as math;

/// A colour in CIELAB (D65 white, 2° observer).
class Lab {
  const Lab(this.l, this.a, this.b);

  final double l;
  final double a;
  final double b;

  /// Chroma C*ab.
  double get chroma => math.sqrt(a * a + b * b);

  /// Hue angle h_ab in degrees, 0..360 (0 = red, 90 = yellow).
  double get hue {
    final h = math.atan2(b, a) * 180 / math.pi;
    return h < 0 ? h + 360 : h;
  }

  /// Individual Typology Angle in degrees (Chardon, Cretois, Hourseau 1991,
  /// Int. J. Cosmet. Sci. 13:191, doi:10.1111/j.1467-2494.1991.tb00561.x):
  /// ITA = atan((L* - 50) / b*). Higher = lighter skin.
  double get ita => math.atan2(l - 50, b) * 180 / math.pi;

  @override
  String toString() =>
      'Lab(${l.toStringAsFixed(2)}, ${a.toStringAsFixed(2)}, ${b.toStringAsFixed(2)})';
}

/// sRGB (IEC 61966-2-1) to CIELAB, D65. Pure functions, no state.
abstract final class ColourScience {
  // D65 reference white (Y = 1).
  static const _xn = 0.95047, _yn = 1.0, _zn = 1.08883;

  static double _linear(int c8) {
    final c = c8 / 255.0;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  static double _f(double t) {
    const e = 216 / 24389; // (6/29)^3
    const k = 24389 / 27;
    return t > e ? math.pow(t, 1 / 3).toDouble() : (k * t + 16) / 116;
  }

  static Lab fromRgb(int r, int g, int b) {
    final rl = _linear(r), gl = _linear(g), bl = _linear(b);
    final x = 0.4124564 * rl + 0.3575761 * gl + 0.1804375 * bl;
    final y = 0.2126729 * rl + 0.7151522 * gl + 0.0721750 * bl;
    final z = 0.0193339 * rl + 0.1191920 * gl + 0.9503041 * bl;
    final fx = _f(x / _xn), fy = _f(y / _yn), fz = _f(z / _zn);
    return Lab(116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz));
  }

  /// CIEDE2000 colour difference with kL = kC = kH = 1, as written in Sharma,
  /// Wu, Dalal (2005), "The CIEDE2000 color-difference formula: implementation
  /// notes, supplementary test data, and mathematical observations", Color Res.
  /// Appl. 30:21-30, doi:10.1002/col.20070.
  static double deltaE2000(Lab x, Lab y) {
    const deg = math.pi / 180;
    final c1 = x.chroma, c2 = y.chroma;
    final cBar = (c1 + c2) / 2;
    final c7 = math.pow(cBar, 7);
    final g = 0.5 * (1 - math.sqrt(c7 / (c7 + math.pow(25, 7))));
    final a1 = (1 + g) * x.a, a2 = (1 + g) * y.a;
    final c1p = math.sqrt(a1 * a1 + x.b * x.b);
    final c2p = math.sqrt(a2 * a2 + y.b * y.b);
    double hp(double b, double a) {
      if (a == 0 && b == 0) return 0;
      final h = math.atan2(b, a) / deg;
      return h < 0 ? h + 360 : h;
    }

    final h1p = hp(x.b, a1), h2p = hp(y.b, a2);
    final dLp = y.l - x.l;
    final dCp = c2p - c1p;
    double dhp;
    if (c1p * c2p == 0) {
      dhp = 0;
    } else if ((h2p - h1p).abs() <= 180) {
      dhp = h2p - h1p;
    } else if (h2p - h1p > 180) {
      dhp = h2p - h1p - 360;
    } else {
      dhp = h2p - h1p + 360;
    }
    final dHp = 2 * math.sqrt(c1p * c2p) * math.sin(dhp / 2 * deg);
    final lBarP = (x.l + y.l) / 2;
    final cBarP = (c1p + c2p) / 2;
    double hBarP;
    if (c1p * c2p == 0) {
      hBarP = h1p + h2p;
    } else if ((h1p - h2p).abs() <= 180) {
      hBarP = (h1p + h2p) / 2;
    } else if (h1p + h2p < 360) {
      hBarP = (h1p + h2p + 360) / 2;
    } else {
      hBarP = (h1p + h2p - 360) / 2;
    }
    final t =
        1 -
        0.17 * math.cos((hBarP - 30) * deg) +
        0.24 * math.cos(2 * hBarP * deg) +
        0.32 * math.cos((3 * hBarP + 6) * deg) -
        0.20 * math.cos((4 * hBarP - 63) * deg);
    final dTheta = 30 * math.exp(-math.pow((hBarP - 275) / 25, 2));
    final cBarP7 = math.pow(cBarP, 7);
    final rc = 2 * math.sqrt(cBarP7 / (cBarP7 + math.pow(25, 7)));
    final l50 = math.pow(lBarP - 50, 2);
    final sl = 1 + 0.015 * l50 / math.sqrt(20 + l50);
    final sc = 1 + 0.045 * cBarP;
    final sh = 1 + 0.015 * cBarP * t;
    final rt = -math.sin(2 * dTheta * deg) * rc;
    final tl = dLp / sl, tc = dCp / sc, th = dHp / sh;
    return math.sqrt(tl * tl + tc * tc + th * th + rt * tc * th);
  }
}

/// Skin categories by ITA° as used by Del Bino, Sok, Bessac, Bernerd (2006),
/// Pigment Cell Res. 19:606-614, doi:10.1111/j.1600-0749.2006.00338.x:
/// very light > 55, light 41..55, intermediate 28..41, tan 10..28,
/// brown -30..10, dark < -30.
enum ItaCategory { veryLight, light, intermediate, tan, brown, dark }

ItaCategory itaCategory(double ita) {
  if (ita > 55) return ItaCategory.veryLight;
  if (ita > 41) return ItaCategory.light;
  if (ita > 28) return ItaCategory.intermediate;
  if (ita > 10) return ItaCategory.tan;
  if (ita > -30) return ItaCategory.brown;
  return ItaCategory.dark;
}
