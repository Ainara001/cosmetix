import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/models/ai_models.dart';
import 'package:cosmetix/models/beauty_profile.dart';
import 'package:cosmetix/services/ai/beauty_profile_merger.dart';
import 'package:cosmetix/services/skin_colour/colour_science.dart';
import 'package:cosmetix/services/skin_colour/skin_colour_estimator.dart';
import 'package:cosmetix/core/face/face_zones.dart';

/// The tone measured on the phone: the person's answer wins, the measurement
/// wins over the language model, an unreliable estimate gives nothing.
void main() {
  const vision = VisionAnalysis(
    skinTone: SkinTone.tan,
    undertone: Undertone.warm,
    colorType: ColorType.autumn,
  );
  final blank = BeautyProfile.fromLabels(skinType: 'Сухая', concerns: const []);

  test('a measured tone wins over the AI tone, not over the answer', () {
    final m = BeautyProfileMerger.merge(
      blank,
      vision,
      measuredTone: SkinTone.light,
    );
    expect(m.profile.skinTone, SkinTone.light);
    expect(m.profile.colorType, ColorType.autumn); // the AI still fills this
    final answered = BeautyProfile.fromLabels(
      skinType: 'Сухая',
      skinTone: 'Средний',
      concerns: const [],
    );
    expect(
      BeautyProfileMerger.merge(
        answered,
        vision,
        measuredTone: SkinTone.light,
      ).profile.skinTone,
      SkinTone.medium,
    );
  });

  test('without the AI the measured tone still fills an empty tone', () {
    final m = BeautyProfileMerger.merge(
      blank,
      null,
      measuredTone: SkinTone.deep,
    );
    expect(m.profile.skinTone, SkinTone.deep);
    expect(m.photoUsed, isTrue);
  });

  SkinColourEstimate estimateOf(
    Lab lab, {
    Set<SkinColourIssue> issues = const {},
  }) => SkinColourEstimate(
    zones: [
      for (final z in SkinColourEstimator.zonesUsed) ZoneColour(z, lab, 500),
    ],
    issues: issues,
  );

  test(
    'ITA° categories map to the five tones; an unreliable one maps to none',
    () {
      // ITA = atan((L - 50) / b)
      expect(estimateOf(const Lab(75, 8, 14)).skinTone, SkinTone.veryLight);
      expect(estimateOf(const Lab(65, 10, 16)).skinTone, SkinTone.light);
      expect(estimateOf(const Lab(60, 12, 16)).skinTone, SkinTone.medium);
      expect(estimateOf(const Lab(55, 12, 18)).skinTone, SkinTone.tan);
      expect(estimateOf(const Lab(40, 14, 18)).skinTone, SkinTone.deep);
      expect(
        estimateOf(
          const Lab(65, 10, 16),
          issues: {SkinColourIssue.unevenLight},
        ).skinTone,
        isNull,
      );
      expect(FaceZone.values, isNotEmpty);
    },
  );
}
