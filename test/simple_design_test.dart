import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/database/catalog_data.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/widgets/product_kind_label.dart';

/// The "what it is · brand" line of a product tile (2026-12-03).
void main() {
  currentLang = AppLang.ru;

  Product p(
    String brand,
    String name,
    String category,
    String inci, {
    String zone = '',
  }) => Product(
    id: 1,
    brand: brand,
    name: name,
    category: category,
    zone: zone,
    price: 0,
    art: 'bottle',
    color: 0xFFFFFFFF,
    description: '',
    naturalPercent: 0,
    createdAt: 0,
    inci: inci,
  );

  test('a product tile says what the product is', () async {
    final c = await CatalogData.load();
    String? of(String name) {
      final s = c.products.singleWhere((x) => x.name == name);
      return ProductKindLabel.of(
        p(s.brand, s.name, s.category, s.inci, zone: s.zone),
      );
    }

    expect(of('Better Than Palette 02 Mahogany Garden'), 'Палетка');
    expect(of('Super Slim Waterproof Mascara'), 'Тушь');
    expect(of('THE Juicy Lasting Tint 01 Pomelo Skin'), 'Тинт');
    expect(of('Advanced Snail 96 Mucin Power Essence'), 'Эссенция');
    expect(of('Dercos Anti-Dandruff Shampoo Normal to Oily Hair'), 'Шампунь');
    expect(ProductKindLabel.of(p('X', 'Y', 'Подарки', '')), 'Набор');
    // nothing to tell: no word, the brand alone stays on the tile
    expect(ProductKindLabel.of(p('X', 'Y', 'Макияж', '')), isNull);
  });
}
