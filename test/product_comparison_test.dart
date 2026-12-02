import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/recommendation.dart';
import 'package:cosmetix/services/product_comparison.dart';

/// The comparison on TEST products (made-up names, prices and lists).
void main() {
  Product p(
    int id,
    String name,
    String inci, {
    int price = 5000,
    String category = 'Уход за лицом',
  }) => Product(
    id: id,
    brand: 'TEST',
    name: name,
    category: category,
    zone: 'Лицо',
    price: price,
    art: 'bottle',
    color: 0,
    description: '',
    naturalPercent: 80,
    createdAt: 1,
    inci: inci,
  );

  final serum = p(
    1,
    'Niacinamide Serum',
    'Water, Niacinamide, Zinc PCA, Glycerin',
    price: 4500,
  );
  final toner = p(
    2,
    'BHA Toner',
    'Water, Salicylic Acid, Niacinamide',
    price: 6000,
  );
  final cleanser = p(
    3,
    'Gel Cleanser',
    'Water, Salicylic Acid, Glycerin',
    price: 0,
  );

  test('common and unique actives', () {
    final r = ProductComparison.compare([serum, toner]);
    expect(r.commonActives, contains('niacinamide'));
    expect(r.uniqueActives(r.items[1]), contains('salicylic'));
    expect(r.uniqueActives(r.items[0]), isNot(contains('niacinamide')));
    expect(
      r.notes.map((n) => n.template),
      contains('Только в {p}: {actives}.'),
    );
  });

  test('prices are compared only when both are verified', () {
    final priced = ProductComparison.compare([serum, toner]);
    final cheaper = priced.notes.firstWhere(
      (n) => n.template.contains('дешевле'),
    );
    expect(cheaper.values['p'], 'TEST Niacinamide Serum');
    expect(cheaper.values['d'], 1500);
    final unpriced = ProductComparison.compare([serum, cleanser]);
    expect(unpriced.notes.any((n) => n.template.contains('дешевле')), isFalse);
    expect(
      unpriced.notes.any((n) => n.template.startsWith('Цена не подтверждена')),
      isTrue,
    );
  });

  test('a rinse-off product next to a leave-on one is pointed out', () {
    final r = ProductComparison.compare([serum, cleanser]);
    expect(
      r.notes.any(
        (n) =>
            n.template.contains('смывается') &&
            n.values['p'] == 'TEST Gel Cleanser',
      ),
      isTrue,
    );
  });

  test(
    'the blacklist comes first, and the profile match is told with both numbers',
    () {
      Recommendation fit(Product x, double score) =>
          Recommendation(product: x, score: score, reasons: const []);
      final r = ProductComparison.compare(
        [serum, toner],
        blacklisted: (id) => id == 2,
        fitOf: (id) => id == 1 ? fit(serum, 0.8) : fit(toner, 0.55),
      );
      expect(r.notes.first.template, contains('чёрного списка'));
      expect(r.notes.first.values['p'], 'TEST BHA Toner');
      final profile = r.notes.firstWhere((n) => n.template.contains('профилю'));
      expect(profile.values, {'p': 'TEST Niacinamide Serum', 'a': 80, 'b': 55});
    },
  );

  test('at most three products; one product gives no differences', () {
    final four = ProductComparison.compare([serum, toner, cleanser, serum]);
    expect(four.items.length, 3);
    expect(ProductComparison.compare([serum]).notes, isEmpty);
  });
}
