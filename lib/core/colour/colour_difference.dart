import 'package:cosmetix/core/colour/colour_science.dart';

/// Lighter or darker than the reference colour (by L*).
enum Lightness { lighter, darker, close }

/// Pinker or yellower than the reference colour (by the hue angle h_ab: a
/// smaller angle is closer to red, a larger one to yellow).
enum HueShift { pinker, yellower, close }

/// The words for the difference between two colours, used by the shade
/// matching and by the try-on comparison alike. The thresholds are
/// engineering choices (docs/shade-matching.md), not published values.
abstract final class ColourDifference {
  /// |ΔL*| up to this is "close in lightness".
  static const lightnessClose = 2.0;

  /// |Δh| (degrees) up to this is "close in hue".
  static const hueClose = 3.0;

  static Lightness lightness(Lab reference, Lab other) {
    final d = other.l - reference.l;
    if (d > lightnessClose) return Lightness.lighter;
    if (d < -lightnessClose) return Lightness.darker;
    return Lightness.close;
  }

  static HueShift hueShift(Lab reference, Lab other) {
    var d = other.hue - reference.hue;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    if (d < -hueClose) return HueShift.pinker;
    if (d > hueClose) return HueShift.yellower;
    return HueShift.close;
  }
}
