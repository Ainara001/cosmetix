import 'dart:ui' show Color;

/// The three zones of stage 1. A zone is the area of the face a product goes on.
/// The order is the order of the layers: the foundation goes on first, under
/// blush, eyeshadow and lipstick.
enum MakeupZone { foundation, lips, eyeshadow, blush }

/// What the user chose for one zone.
class ZoneLook {
  const ZoneLook({
    required this.color,
    this.intensity = 0.6,
    this.enabled = true,
    this.opacity,
  });

  final Color color;

  /// How much of the product colour a full layer shows through (0..1): a sheer
  /// tint has a low value, a full-coverage lipstick a high one. Null: the engine
  /// uses its default for the kind of product. It will come from the measured
  /// opacity of a shade once that is in the catalog; today nothing measured
  /// exists, so it is null.
  final double? opacity;

  /// 0 = nothing is applied, 1 = the strongest this module applies.
  final double intensity;
  final bool enabled;

  /// True when this zone changes the photo at all.
  bool get active => enabled && intensity > 0;

  ZoneLook copyWith({
    Color? color,
    double? intensity,
    bool? enabled,
    double? opacity,
  }) => ZoneLook(
    color: color ?? this.color,
    intensity: intensity ?? this.intensity,
    enabled: enabled ?? this.enabled,
    opacity: opacity ?? this.opacity,
  );
}

/// A complete virtual look: one [ZoneLook] per zone.
class MakeupLook {
  const MakeupLook({
    this.foundation = const ZoneLook(
      color: Color(0xFFD9B79A),
      intensity: 0.6,
      enabled: false, // off until the person picks a tone
    ),
    this.lips = const ZoneLook(color: Color(0xFFB03A48)),
    this.eyeshadow = const ZoneLook(color: Color(0xFF8A6A7A), intensity: 0.5),
    this.blush = const ZoneLook(color: Color(0xFFE08A8A), intensity: 0.5),
  });

  final ZoneLook foundation;
  final ZoneLook lips;
  final ZoneLook eyeshadow;
  final ZoneLook blush;

  ZoneLook of(MakeupZone zone) => switch (zone) {
    MakeupZone.foundation => foundation,
    MakeupZone.lips => lips,
    MakeupZone.eyeshadow => eyeshadow,
    MakeupZone.blush => blush,
  };

  MakeupLook withZone(MakeupZone zone, ZoneLook value) => switch (zone) {
    MakeupZone.foundation => MakeupLook(
      foundation: value,
      lips: lips,
      eyeshadow: eyeshadow,
      blush: blush,
    ),
    MakeupZone.lips => MakeupLook(
      foundation: foundation,
      lips: value,
      eyeshadow: eyeshadow,
      blush: blush,
    ),
    MakeupZone.eyeshadow => MakeupLook(
      foundation: foundation,
      lips: lips,
      eyeshadow: value,
      blush: blush,
    ),
    MakeupZone.blush => MakeupLook(
      foundation: foundation,
      lips: lips,
      eyeshadow: eyeshadow,
      blush: value,
    ),
  };

  /// No zone changes the photo.
  bool get isEmpty =>
      !foundation.active &&
      !lips.active &&
      !eyeshadow.active &&
      !blush.active;
}
