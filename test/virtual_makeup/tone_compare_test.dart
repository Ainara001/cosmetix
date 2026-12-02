import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/features/virtual_makeup/domain/makeup_look.dart';
import 'package:cosmetix/features/virtual_makeup/engine/makeup_backend.dart';
import 'package:cosmetix/features/virtual_makeup/engine/pigment_backend.dart';
import 'package:cosmetix/features/virtual_makeup/engine/tone_compare.dart';
import 'package:cosmetix/services/shade_matching/shade_matcher.dart';

import 'package:cosmetix/features/virtual_makeup/ui/virtual_makeup_controller.dart';

import 'screen_test.dart' show FakeLandmarks, pngOf;
import 'synthetic_face.dart';

/// Several tones on one (synthetic, TEST) photo with the same intensity and
/// coverage: only the tone differs, and the differences are told by numbers.
void main() {
  const backend = PigmentBackend();
  final s = SyntheticFace.build();
  final face = PreparedFace.from(s.image, s.points);
  const base = MakeupLook(
    foundation: ZoneLook(
      color: Color(0xFF000000),
      intensity: 0.8,
      enabled: false,
      opacity: 0.6,
    ),
    lips: ZoneLook(color: Color(0xFFB03A48), enabled: false),
    eyeshadow: ZoneLook(color: Color(0xFF000000), enabled: false),
    blush: ZoneLook(color: Color(0xFF000000), enabled: false),
  );

  ToneDifference diff(Color c) {
    final look = ToneCompare.lookFor(
      base,
      ToneOption(colour: c, label: 'TEST'),
    );
    final out = backend.renderSync(MakeupRequest(face: face, look: look));
    return ToneCompare.difference(face, out);
  }

  test(
    'the same intensity and coverage for every tone, only the colour changes',
    () {
      final a = ToneCompare.lookFor(
        base,
        const ToneOption(colour: Color(0xFFEFD3BD), label: 'a'),
      );
      final b = ToneCompare.lookFor(
        base,
        const ToneOption(colour: Color(0xFF946746), label: 'b'),
      );
      expect(a.foundation.intensity, b.foundation.intensity);
      expect(a.foundation.opacity, b.foundation.opacity);
      expect(a.foundation.enabled && b.foundation.enabled, isTrue);
      expect(a.foundation.color, isNot(b.foundation.color));
    },
  );

  test('a light tone makes the skin lighter, a deep one darker', () {
    final light = diff(const Color(0xFFF5E2D2));
    final deep = diff(const Color(0xFF6B4630));
    expect(light.lightness, Lightness.lighter);
    expect(deep.lightness, Lightness.darker);
    expect(deep.deltaE, greaterThan(light.deltaE * 0.5));
  });

  test('a pink tone shifts the hue to pink, a yellow one to yellow', () {
    expect(diff(const Color(0xFFE8B4B0)).hueShift, HueShift.pinker);
    expect(diff(const Color(0xFFE0C890)).hueShift, HueShift.yellower);
  });

  testWidgets('the controller renders up to three tones and refuses a fourth', (
    t,
  ) async {
    final c = VirtualMakeupController(
      landmarks: FakeLandmarks([s.points]),
      debounce: Duration.zero,
    );
    addTearDown(c.dispose);
    late Uint8List png;
    await t.runAsync(() async => png = await pngOf(s.image));
    await t.runAsync(() => c.loadPhoto(png));
    const tones = [
      ToneOption(colour: Color(0xFFEFD3BD), label: 'Светлый'),
      ToneOption(colour: Color(0xFFD1A988), label: 'Бежевый'),
      ToneOption(colour: Color(0xFF946746), label: 'Смуглый'),
    ];
    for (final o in tones) {
      expect(c.addTone(o), isTrue);
    }
    expect(
      c.addTone(const ToneOption(colour: Color(0xFF6B4630), label: 'Тёмный')),
      isFalse,
    );
    expect(c.addTone(tones.first), isFalse, reason: 'no duplicates');
    for (var i = 0; i < 40 && c.toneImages.length < 3; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
    expect(c.toneImages.length, 3);
    expect(c.toneDiffs.first!.lightness, Lightness.lighter);
    expect(c.toneDiffs.last!.lightness, Lightness.darker);
    c.removeTone(1);
    for (var i = 0; i < 40 && c.toneImages.length != 2; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
    expect(c.toneOptions.length, 2);
    expect(c.toneImages.length, 2);
  });
}
