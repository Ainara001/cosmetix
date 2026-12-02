import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/core/face/capture_guidance.dart';
import 'package:cosmetix/features/virtual_makeup/domain/face_quality.dart';
import 'package:cosmetix/features/virtual_makeup/engine/makeup_backend.dart';
import 'package:cosmetix/features/virtual_makeup/engine/rgba_image.dart';

import 'synthetic_face.dart';

/// The try-on warns about the light of the photo with the same thresholds as
/// the photo check of the skin analysis: a dark face, a blown-out face.
void main() {
  RgbaImage scaled(RgbaImage src, double k, {double add = 0}) {
    final out = src.copy();
    for (var i = 0; i < out.pixels.length; i++) {
      if (i % 4 == 3) continue; // alpha
      out.pixels[i] = (src.pixels[i] * k + add).round().clamp(0, 255);
    }
    return out;
  }

  final s = SyntheticFace.build(seed: 7);

  test('a normally lit synthetic face gives no light warning', () {
    final q = PreparedFace.from(s.image, s.points).quality;
    expect(q.issues, isNot(contains(QualityIssue.darkPhoto)));
    expect(q.issues, isNot(contains(QualityIssue.overexposed)));
    final light = FaceLight.measure(
      s.image,
      PreparedFace.from(s.image, s.points).masks.skin,
    )!;
    expect(light.p95Luma, greaterThanOrEqualTo(CaptureThresholds.minFaceLuma));
  });

  test('the same face in dim light is flagged as dark', () {
    final dark = scaled(s.image, 0.35);
    final f = PreparedFace.from(dark, s.points);
    expect(
      FaceLight.measure(dark, f.masks.skin)!.p95Luma,
      lessThan(CaptureThresholds.minFaceLuma),
    );
    expect(f.quality.issues, contains(QualityIssue.darkPhoto));
    expect(f.quality.issues, isNot(contains(QualityIssue.overexposed)));
  });

  test('a blown-out face is flagged as overexposed', () {
    final bright = scaled(s.image, 1.0, add: 120);
    final f = PreparedFace.from(bright, s.points);
    expect(
      FaceLight.measure(bright, f.masks.skin)!.clippedPct,
      greaterThan(CaptureThresholds.maxClippedPct),
    );
    expect(f.quality.issues, contains(QualityIssue.overexposed));
    expect(f.quality.issues, isNot(contains(QualityIssue.darkPhoto)));
  });
}
