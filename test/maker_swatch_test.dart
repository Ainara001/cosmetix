import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_theme.dart';
import 'package:cosmetix/core/utils/formatters.dart';
import 'package:cosmetix/database/catalog_data.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/database/smaller_size_data.dart';
import 'package:cosmetix/database/try_on_data.dart';
import 'package:cosmetix/widgets/smaller_size_card.dart';

/// 2026-12-03: a shade colour from the brand's own shade chip and the
/// smaller sizes of catalog products, both checked by hand.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  const pomelo = 'THE Juicy Lasting Tint 01 Pomelo Skin';

  test(
    'Pomelo Skin: the colour of the brand chip, called approximate',
    () async {
      final c = await CatalogData.load();
      final p = c.products.singleWhere((p) => p.name == pomelo);
      final t = p.tryOn!;
      expect(t.colour, 0xFFB75F4F); // rgb(183 95 79) on romandbeauty.com
      expect(p.shade, t.colour);
      expect(t.colourStatus, TryOnStatus.swatchSampled);
      expect(t.colourSource, contains('UTJT01'));
      expect(t.isApproximate, isTrue);
    },
  );

  test(
    'a v27 database gets the new colour of the tint, and only that',
    () async {
      final dir = await Directory.systemTemp.createTemp('cx_v28');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/c.db';
      final a = DatabaseHelper(path: path);
      final db = await a.database;
      final id = (await db.query(
        'products',
        where: 'name = ?',
        whereArgs: [pomelo],
      )).single['id'];
      // back to v27: the old estimate
      await db.update('products', {'shade': 4292583820}, where: 'id = $id');
      await db.update('product_shades', {
        'colour': 4292583820,
        'colour_status': 'legacy_estimate',
        'colour_source': 'old',
      }, where: 'product_id = $id');
      final others = await db.query(
        'product_shades',
        where: 'product_id <> ?',
        whereArgs: [id],
      );
      await db.setVersion(27);
      await a.close();

      final b = DatabaseHelper(path: path);
      final db2 = await b.database;
      expect(await db2.getVersion(), DatabaseHelper.dbVersion);
      final s = (await db2.query(
        'product_shades',
        where: 'product_id = ?',
        whereArgs: [id],
      )).single;
      expect(s['colour'], 0xFFB75F4F);
      expect(s['colour_status'], 'swatch_sampled');
      expect(
        (await db2.query('products', where: 'id = $id')).single['shade'],
        0xFFB75F4F,
      );
      final line = (await db2.query(
        'product_lines',
        where: 'line_key = ?',
        whereArgs: ['Rom&nd|the juicy lasting tint'],
      )).single;
      expect(line['confidence'], 'official_page');
      expect(
        await db2.query(
          'product_shades',
          where: 'product_id <> ?',
          whereArgs: [id],
        ),
        others,
      );
      await b.close();
    },
  );

  test(
    'smaller sizes: real products, checked prices, the spread rule',
    () async {
      final items = SmallerSize.parse(
        File(SmallerSize.asset).readAsStringSync(),
      );
      expect(items, isNotEmpty);
      final keys = (await CatalogData.load()).byKey;
      final raw = File(SmallerSize.asset).readAsStringSync();
      for (final s in items) {
        expect(keys, contains(s.productKey));
        expect(s.url, startsWith('https://kaspi.kz/shop/p/'));
        final n = int.parse(RegExp(r'(\d+) продавц').firstMatch(s.source)![1]!);
        expect(n, greaterThanOrEqualTo(3));
        expect(raw, contains('медиана ${s.price}'));
      }
      final cerave = items.singleWhere(
        (s) => s.productKey == 'CeraVe|Moisturizing Cream',
      );
      expect(cerave.volumeText, '50 мл');
      expect(cerave.price, 1466);
      expect(
        () => SmallerSize.parse('{"items":[{"product":"A|B","price":0}]}'),
        throwsFormatException,
      );
    },
  );

  testWidgets('the card: size, price and the check date; nothing for others', (
    t,
  ) async {
    final items = [
      SmallerSize(
        productKey: 'A|B',
        volumeText: '50 мл',
        store: 'Kaspi Магазин',
        city: 'Астана',
        price: 1466,
        url: 'https://kaspi.kz/shop/p/x/',
        checkedAt: DateTime(2026, 12, 3).millisecondsSinceEpoch,
        source: 'test',
      ),
    ];
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              SmallerSizeCard(productKey: 'A|B', items: items),
              SmallerSizeCard(productKey: 'C|D', items: items),
            ],
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('smaller-size')), findsOneWidget);
    expect(find.text('Меньший объём, чтобы попробовать'), findsOneWidget);
    expect(find.text('50 мл · Kaspi Магазин'), findsOneWidget);
    expect(find.text(Formatters.price(1466)), findsOneWidget);
    expect(find.textContaining('03.12.2026'), findsOneWidget);
  });
}
