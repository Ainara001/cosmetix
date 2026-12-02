import '../domain/face_geometry.dart';
import '../domain/face_quality.dart';
import '../domain/makeup_look.dart';
import 'polygon_raster.dart';
import 'protection_mask.dart';
import 'rgba_image.dart';
import 'zone_masks.dart';

/// What a backend can do. Stage 1 has one backend (colour transfer). A later
/// backend (for example a generative model that copies the makeup of a
/// REFERENCE photo) implements the same interface and says so here.
class BackendCapabilities {
  const BackendCapabilities({
    required this.supportsReference,
    required this.runsOnDevice,
  });

  /// Can the backend copy a look from a reference photo?
  final bool supportsReference;

  /// Does the photo stay on the phone?
  final bool runsOnDevice;
}

/// One photo, ready to be made up: the pixels, the face mesh, the zone masks
/// and what was found about the face.
class PreparedFace {
  PreparedFace({
    required this.image,
    required this.points,
    required this.masks,
    required this.quality,
  });

  /// Detects nothing: the points come from a landmark provider.
  factory PreparedFace.from(
    RgbaImage image,
    FacePoints points, {
    int faceCount = 1,
  }) {
    final masks = ZoneMaskBuilder.build(points, image.width, image.height);
    final light = FaceLight.measure(image, masks.skin);
    return PreparedFace(
      image: image,
      points: points,
      masks: masks,
      quality: FaceQuality.assess(
        points,
        image.width,
        count: faceCount,
        faceP95Luma: light?.p95Luma,
        clippedPct: light?.clippedPct,
      ),
    );
  }

  final RgbaImage image;
  final FacePoints points;
  final ZoneMasks masks;
  final FaceQuality quality;

  MaskPatch maskOf(MakeupZone zone) => switch (zone) {
    MakeupZone.foundation => masks.foundation ?? MaskPatch(0, 0, 0, 0),
    MakeupZone.lips => masks.lips,
    MakeupZone.eyeshadow => masks.eyeshadow,
    MakeupZone.blush => masks.blush,
  };

  /// Backends keep their per-photo caches here.
  final Map<String, Object> cache = {};
}

/// What a backend gets for one render.
class MakeupRequest {
  const MakeupRequest({
    required this.face,
    required this.look,
    this.protection,
    this.reference,
  });

  final PreparedFace face;
  final MakeupLook look;

  /// Pixels that must stay exactly as in the photo.
  final ProtectionMask? protection;

  /// A reference photo for backends that can copy a look (see capabilities).
  final RgbaImage? reference;
}

/// The contract every makeup engine keeps:
///
/// 1. the result has the size of the photo;
/// 2. a pixel with protection 1, or outside every zone, is returned byte for
///    byte as in the photo;
/// 3. the photo is NOT smoothed, retouched or cleaned: pores, acne, scars and
///    redness stay (the engine only shifts colours, it never filters pixels).
abstract interface class MakeupBackend {
  String get id;
  BackendCapabilities get capabilities;

  Future<RgbaImage> render(MakeupRequest request);
}

/// A backend that can also render at once (no await): the app, the tests and the
/// evaluation tool use this to compare engines on the same photos.
abstract interface class SyncMakeupBackend implements MakeupBackend {
  RgbaImage renderSync(MakeupRequest request);
}

/// How the face skin is lit, measured like the photo check of the skin
/// analysis (BT.601 luma): the brightest 5% and the share blown out (250+).
/// Measured on the skin mask (the face oval without eyes, brows and lips).
class FaceLight {
  const FaceLight(this.p95Luma, this.clippedPct);

  final double p95Luma;
  final double clippedPct;

  /// Null when the mask has no skin pixel.
  static FaceLight? measure(RgbaImage image, MaskPatch skin) {
    final hist = List<int>.filled(256, 0);
    var n = 0, clipped = 0;
    for (var py = 0; py < skin.height; py++) {
      for (var px = 0; px < skin.width; px++) {
        if (skin.data[py * skin.width + px] < 0.5) continue;
        final x = skin.x0 + px, y = skin.y0 + py;
        if (x < 0 || y < 0 || x >= image.width || y >= image.height) continue;
        final o = (y * image.width + x) * 4;
        final p = image.pixels;
        final l = (0.299 * p[o] + 0.587 * p[o + 1] + 0.114 * p[o + 2])
            .round()
            .clamp(0, 255);
        hist[l]++;
        n++;
        if (l >= 250) clipped++;
      }
    }
    if (n == 0) return null;
    final want = (0.95 * n).ceil();
    var acc = 0, p95 = 255;
    for (var v = 0; v < 256; v++) {
      acc += hist[v];
      if (acc >= want) {
        p95 = v;
        break;
      }
    }
    return FaceLight(p95.toDouble(), 100.0 * clipped / n);
  }
}
