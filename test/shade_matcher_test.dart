import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/repositories/foundation_shade_repository.dart';
import 'package:cosmetix/services/shade_matching/shade_matcher.dart';
import 'package:cosmetix/services/skin_colour/colour_science.dart';

/// The shade matching on TEST shades (made-up colours, never shipped data).
void main() {
  ComplexionInfo info({String? coverage, String? finish}) => ComplexionInfo(
    productId: 1,
    type: 'foundation',
    coverage: coverage,
    finish: finish,
    spf: null,
    sourceUrl: 'https://example.test',
    checkedAt: null,
    confidence: 'third_party',
    note: null,
    shades: const [],
  );

  ShadeCandidate c(
    String code,
    Lab? lab, {
    int price = 5000,
    bool blacklisted = false,
    String? coverage,
    String? finish,
  }) => ShadeCandidate(
    productId: code.hashCode,
    productName: 'TEST $code',
    price: price,
    blacklisted: blacklisted,
    info: info(coverage: coverage, finish: finish),
    shade: FoundationShade(
      code: code,
      name: null,
      colour: null,
      labL: lab?.l,
      labA: lab?.a,
      labB: lab?.b,
      colourStatus: lab == null ? 'missing' : 'measured_swatch',
      colourSource: lab == null ? null : 'test',
      undertone: null,
      depthLabel: null,
      sourceUrl: 'https://example.test',
      confidence: 'third_party',
    ),
  );

  const skin = Lab(66, 11, 17);

  test(
    'the closest colour comes first; a shade without colour is excluded, not guessed',
    () {
      final r = ShadeMatcher.match(const ShadeNeed(skin: skin), [
        c('far', const Lab(50, 14, 22)),
        c('near', const Lab(66.5, 10.5, 17.5)),
        c('no-colour', null),
      ]);
      expect(r.matches.map((m) => m.candidate.shade.code), ['near', 'far']);
      expect(r.matches.first.deltaE, lessThan(2));
      expect(r.exclusions.single.reason, contains('не измерен'));
    },
  );

  test('lighter / darker and pinker / yellower are told from the numbers', () {
    final r = ShadeMatcher.match(const ShadeNeed(skin: skin), [
      c('lighter', const Lab(72, 11, 17)),
      c('darker', const Lab(58, 11, 17)),
      c('pinker', const Lab(66, 16, 12)),
      c('yellower', const Lab(66, 6, 22)),
    ]);
    Map<String, ShadeMatch> by = {
      for (final m in r.matches) m.candidate.shade.code: m,
    };
    expect(by['lighter']!.lightness, Lightness.lighter);
    expect(by['darker']!.lightness, Lightness.darker);
    expect(by['pinker']!.hueShift, HueShift.pinker);
    expect(by['yellower']!.hueShift, HueShift.yellower);
    expect(by['lighter']!.hueShift, HueShift.close);
  });

  test(
    'blacklist and budget exclude with a reason; unconfirmed price fails a budget',
    () {
      final r = ShadeMatcher.match(const ShadeNeed(skin: skin, budget: 6000), [
        c('banned', const Lab(66, 11, 17), blacklisted: true),
        c('expensive', const Lab(66, 11, 17), price: 9000),
        c('no-price', const Lab(66, 11, 17), price: 0),
        c('ok', const Lab(64, 11, 17), price: 5000),
      ]);
      expect(r.matches.single.candidate.shade.code, 'ok');
      final reasons = {
        for (final e in r.exclusions) e.candidate.shade.code: e.reason,
      };
      expect(reasons['banned'], contains('чёрного списка'));
      expect(reasons['expensive'], contains('бюджета'));
      expect(reasons['no-price'], contains('не подтверждена'));
    },
  );

  test('a different stated finish moves a shade down, never out', () {
    final r = ShadeMatcher.match(const ShadeNeed(skin: skin, finish: 'matte'), [
      c('radiant', const Lab(66.2, 11, 17), finish: 'radiant'),
      c('matte', const Lab(65, 11, 17), finish: 'matte'),
    ]);
    expect(r.matches.map((m) => m.candidate.shade.code), ['matte', 'radiant']);
    expect(r.matches.last.finishMatches, isFalse);
  });

  test('closeness words are bands of ΔE00, not percentages', () {
    expect(ShadeMatcher.closeness(1), contains('Очень близко'));
    expect(ShadeMatcher.closeness(3), contains('Близко'));
    expect(ShadeMatcher.closeness(7), contains('Заметно'));
    expect(ShadeMatcher.closeness(12), contains('Сильно'));
    expect(ShadeMatcher.closeness(1), isNot(contains('%')));
  });
}
