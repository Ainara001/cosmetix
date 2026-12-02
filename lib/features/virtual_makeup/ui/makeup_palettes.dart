import 'dart:ui' show Color;

import '../domain/makeup_look.dart';

/// A named colour the user can pick. The names are Russian source texts and are
/// translated with `tr` where they are shown.
class MakeupSwatch {
  const MakeupSwatch(this.name, this.color);
  final String name;
  final Color color;
}

class MakeupPalettes {
  MakeupPalettes._();

  static const lips = [
    MakeupSwatch('Винный', Color(0xFFB03A48)),
    MakeupSwatch('Розовый', Color(0xFFD9566B)),
    MakeupSwatch('Коралловый', Color(0xFFC75B4A)),
    MakeupSwatch('Ягодный', Color(0xFF8E2F3C)),
    MakeupSwatch('Нюд', Color(0xFFE8998D)),
    MakeupSwatch('Сливовый', Color(0xFF6B2A3A)),
  ];

  static const eyeshadow = [
    MakeupSwatch('Мальва', Color(0xFF8A6A7A)),
    MakeupSwatch('Бронза', Color(0xFFB08A6A)),
    MakeupSwatch('Серо-синий', Color(0xFF5B6B8A)),
    MakeupSwatch('Шалфей', Color(0xFF6A8A6F)),
    MakeupSwatch('Дымчатый', Color(0xFF3E3A46)),
    MakeupSwatch('Шампань', Color(0xFFC9A27A)),
  ];

  static const blush = [
    MakeupSwatch('Розовый', Color(0xFFE08A8A)),
    MakeupSwatch('Персиковый', Color(0xFFF0A08A)),
    MakeupSwatch('Малиновый', Color(0xFFD96F7D)),
    MakeupSwatch('Терракотовый', Color(0xFFC98A7A)),
    MakeupSwatch('Нежный', Color(0xFFE8B0A8)),
  ];

  /// Colours to try a tone with in "own colour" mode: a neutral range from
  /// light to deep, NOT the colours of any product.
  static const foundation = [
    MakeupSwatch('Светлый', Color(0xFFEFD3BD)),
    MakeupSwatch('Светло-бежевый', Color(0xFFE2C1A4)),
    MakeupSwatch('Бежевый', Color(0xFFD1A988)),
    MakeupSwatch('Средний', Color(0xFFB98B67)),
    MakeupSwatch('Смуглый', Color(0xFF946746)),
    MakeupSwatch('Тёмный', Color(0xFF6B4630)),
  ];

  static List<MakeupSwatch> of(MakeupZone zone) => switch (zone) {
    MakeupZone.foundation => foundation,
    MakeupZone.lips => lips,
    MakeupZone.eyeshadow => eyeshadow,
    MakeupZone.blush => blush,
  };

  /// Russian source name of a zone (translated where shown).
  static String zoneName(MakeupZone zone) => switch (zone) {
    MakeupZone.foundation => 'Тон',
    MakeupZone.lips => 'Помада',
    MakeupZone.eyeshadow => 'Тени',
    MakeupZone.blush => 'Румяна',
  };
}
