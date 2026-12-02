import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/core/face/face_geometry.dart';
import 'package:cosmetix/core/face/face_points.dart';
import 'package:cosmetix/core/face/face_zones.dart';
import 'package:cosmetix/services/photo_check/photo_pixels.dart';
import 'package:cosmetix/core/colour/colour_science.dart';

/// The colour measured in one zone of the face.
class ZoneColour {
  ZoneColour(this.zone, this.lab, this.samples, {double? a85})
    : a85 = a85 ?? lab.a;

  final FaceZone zone;

  /// Median L*, a*, b* of the kept skin pixels.
  final Lab lab;
  final int samples;

  /// The 85th percentile of a* of the zone's skin pixels (before the
  /// lightness trim): the redness of the reddest part of the zone (a patch
  /// that covers only part of a cheek).
  final double a85;
}

/// Why an estimate is not reliable. Each one is a reason to ask for a new
/// photo, never something the app corrects silently.
enum SkinColourIssue {
  /// Fewer than [SkinColourEstimator.minZones] zones had enough skin.
  tooFewZones,

  /// The two cheeks differ a lot in lightness: light from one side.
  unevenLight,

  /// The skin pixels are not in the red-yellow quadrant (a* or b* <= 0):
  /// coloured light or a strong filter.
  colourCast,
}

/// The local estimate of the natural skin colour of a photo. An ESTIMATE: the
/// camera is not colour-calibrated, so the numbers depend on light, white
/// balance and processing. Never shown as a measurement.
class SkinColourEstimate {
  const SkinColourEstimate({required this.zones, required this.issues});

  final List<ZoneColour> zones;
  final Set<SkinColourIssue> issues;

  bool get reliable => issues.isEmpty;

  /// Median of the zone medians (each zone counts once, a big zone does not
  /// outweigh the others). Null without zones.
  Lab? get overall {
    if (zones.isEmpty) return null;
    double med(Iterable<double> v) => _median(v.toList());
    return Lab(
      med(zones.map((z) => z.lab.l)),
      med(zones.map((z) => z.lab.a)),
      med(zones.map((z) => z.lab.b)),
    );
  }

  /// The app's skin tone from the ITA° category, only for a reliable
  /// estimate. brown and dark both map to `deep` (the app has five tones).
  SkinTone? get skinTone {
    if (!reliable) return null;
    return switch (itaCategoryOf) {
      ItaCategory.veryLight => SkinTone.veryLight,
      ItaCategory.light => SkinTone.light,
      ItaCategory.intermediate => SkinTone.medium,
      ItaCategory.tan => SkinTone.tan,
      ItaCategory.brown || ItaCategory.dark => SkinTone.deep,
      null => null,
    };
  }

  ItaCategory? get itaCategoryOf {
    final o = overall;
    return o == null ? null : itaCategory(o.ita);
  }
}

/// Measures the skin colour in the forehead, both cheeks and the chin of the
/// main face, from the 478 points of the face mesh.
///
/// Only skin pixels count: eyes, brows and lips are cut out with a margin
/// (`FaceZones`), the nose is not used (shine and shadows), and in every zone
/// the darkest and the brightest 15 % of the pixels by L* (shadows,
/// highlights) and clipped pixels are dropped before the median is taken.
/// The jawline and the neck are NOT measured: the mesh does not cover the neck
/// and its contour runs into hair and background.
class SkinColourEstimator {
  const SkinColourEstimator();

  static const zonesUsed = [
    FaceZone.forehead,
    FaceZone.cheekRight,
    FaceZone.cheekLeft,
    FaceZone.chin,
  ];

  /// At most this many pixels are looked at per zone (a grid over the zone).
  static const maxSamples = 2500;

  /// A zone with fewer kept pixels is not used.
  static const minSamples = 120;
  static const minZones = 3;

  /// Share of the darkest and of the brightest pixels dropped in each zone.
  static const trim = 0.15;

  /// Cheeks further apart than this in L* (median) mean light from one side.
  static const maxCheekDeltaL = 8.0;

  SkinColourEstimate estimate(PhotoPixels photo, List<Offset> mesh) =>
      estimateFace(
        photo,
        FaceGeometry(
          FacePoints(mesh),
          imageSize: Size(photo.width.toDouble(), photo.height.toDouble()),
        ),
      );

  /// The same, for a face already in the photo's pixel coordinates.
  SkinColourEstimate estimateFace(PhotoPixels photo, FaceGeometry face) {
    final zones = FaceZones.of(face);
    final out = <ZoneColour>[];
    for (final z in zonesUsed) {
      if (!zones.visible(z)) continue;
      final c = _zone(photo, zones, z);
      if (c != null) out.add(c);
    }
    final issues = <SkinColourIssue>{};
    if (out.length < minZones) issues.add(SkinColourIssue.tooFewZones);
    ZoneColour? find(FaceZone z) {
      for (final c in out) {
        if (c.zone == z) return c;
      }
      return null;
    }

    final l = find(FaceZone.cheekLeft), r = find(FaceZone.cheekRight);
    if (l != null && r != null && (l.lab.l - r.lab.l).abs() > maxCheekDeltaL) {
      issues.add(SkinColourIssue.unevenLight);
    }
    final o = SkinColourEstimate(zones: out, issues: const {}).overall;
    if (o != null && (o.a <= 0 || o.b <= 0)) {
      issues.add(SkinColourIssue.colourCast);
    }
    return SkinColourEstimate(zones: out, issues: issues);
  }

  ZoneColour? _zone(PhotoPixels photo, FaceZones zones, FaceZone z) {
    final poly = zones.polygon(z);
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final p in poly) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    minX = math.max(0, minX);
    minY = math.max(0, minY);
    maxX = math.min(photo.width - 1.0, maxX);
    maxY = math.min(photo.height - 1.0, maxY);
    if (maxX <= minX || maxY <= minY) return null;
    final area = (maxX - minX) * (maxY - minY);
    final step = math.max(1.0, math.sqrt(area / maxSamples));
    final labs = <Lab>[];
    for (var y = minY; y <= maxY; y += step) {
      for (var x = minX; x <= maxX; x += step) {
        final p = Offset(x, y);
        if (zones.zoneAt(p) != z) continue;
        final i = (y.toInt() * photo.width + x.toInt()) * 4;
        final r = photo.rgba[i], g = photo.rgba[i + 1], b = photo.rgba[i + 2];
        // clipped or crushed channels carry no colour information
        if (math.max(r, math.max(g, b)) >= 250) continue;
        if (math.min(r, math.min(g, b)) <= 5) continue;
        labs.add(ColourScience.fromRgb(r, g, b));
      }
    }
    if (labs.isEmpty) return null;
    labs.sort((x, y) => x.l.compareTo(y.l));
    final cut = (labs.length * trim).floor();
    final kept = labs.sublist(cut, labs.length - cut);
    if (kept.length < minSamples) return null;
    final as = [for (final c in kept) c.a]..sort();
    // redness: over ALL skin pixels of the zone, before the lightness trim (a
    // red patch is often darker than the skin and would be trimmed away)
    final asAll = [for (final c in labs) c.a]..sort();
    return ZoneColour(
      z,
      Lab(
        _median([for (final c in kept) c.l]),
        _median(as),
        _median([for (final c in kept) c.b]),
      ),
      kept.length,
      a85: asAll[(asAll.length * 0.85).floor().clamp(0, asAll.length - 1)],
    );
  }
}

double _median(List<double> v) {
  final s = [...v]..sort();
  final n = s.length;
  return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

/// Zones that look redder than the rest of the face on this photo: the a* of
/// the zone minus the median a* of the other measured zones (the lesional vs
/// non-lesional Δa* of Logger et al. 2020, Skin Res. Technol. 26:804,
/// doi:10.1111/srt.12878). A HINT for the person, who decides whether to mark
/// redness; never a diagnosis. a* from an uncalibrated phone photo separates
/// degrees of redness only roughly (Sensors 2021, 21:1285,
/// doi:10.3390/s21041285), so nothing is decided from it automatically.
///
/// [minDeltaA] is an engineering threshold, not a published one.
List<FaceZone> redderZones(SkinColourEstimate e, {double minDeltaA = 4.0}) {
  if (e.zones.length < SkinColourEstimator.minZones ||
      e.issues.contains(SkinColourIssue.colourCast)) {
    return const [];
  }
  // the whole zone (median) or its reddest part (85th percentile), each
  // against the same measure of the other zones
  double others(FaceZone z, double Function(ZoneColour) f) => _median([
    for (final o in e.zones)
      if (o.zone != z) f(o),
  ]);
  return [
    for (final z in e.zones)
      if (z.lab.a - others(z.zone, (o) => o.lab.a) >= minDeltaA ||
          z.a85 - others(z.zone, (o) => o.a85) >= minDeltaA)
        z.zone,
  ];
}
