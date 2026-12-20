import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/app.dart';
import 'package:cosmetix/core/i18n/translations_en.dart';
import 'package:cosmetix/core/i18n/translations_kk.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/product_collection.dart';
import 'package:cosmetix/repositories/product_repository.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/services/ingredient_catalog.dart';
import 'widget_test.dart' show pumpUntil;

/// "Подборки по составу" on the home screen (2026-12-20).
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('on the real catalog', () {
    late DatabaseHelper helper;
    late List<Product> all;

    setUp(() async {
      helper = DatabaseHelper(path: inMemoryDatabasePath);
      all = await ProductRepository(helper).getAll(1);
    });
    tearDown(() => helper.close());

    test('every collection has enough products to be shown', () {
      for (final c in ProductCollection.all) {
        expect(
          c.productsOf(all).length,
          greaterThanOrEqualTo(ProductCollection.minProducts),
          reason: c.key,
        );
      }
    });

    test('every product in a collection really fits its composition', () {
      for (final c in ProductCollection.all) {
        final f = c.filter;
        for (final p in c.productsOf(all)) {
          final found = IngredientCatalog.of(p);
          expect(p.category, 'Уход за лицом', reason: '${c.key} ${p.name}');
          expect(p.zone, 'Лицо', reason: '${c.key} ${p.name}');
          if (f.withIngredients.isNotEmpty) {
            expect(
              f.withIngredients.any(found.contains),
              isTrue,
              reason: '${c.key} ${p.name}',
            );
          }
          for (final code in f.withoutIngredients) {
            expect(p.inci.trim(), isNotEmpty, reason: p.name);
            expect(found, isNot(contains(code)), reason: '${c.key} ${p.name}');
          }
        }
      }
    });

    test('the lip mask is not in a face shelf', () {
      for (final c in ProductCollection.all) {
        expect(
          c.productsOf(all).map((p) => p.name),
          isNot(contains('Lip Sleeping Mask')),
          reason: c.key,
        );
      }
    });
  });

  test('collections use only known ingredient codes', () {
    for (final c in ProductCollection.all) {
      for (final code in {
        ...c.filter.withIngredients,
        ...c.filter.withoutIngredients,
      }) {
        expect(IngredientCatalog.byCode(code), isNotNull, reason: code);
      }
    }
  });

  test('every collection text has Kazakh and English', () {
    final texts = [
      'Подборки по составу',
      'Собраны по опубликованному составу, а не по отзывам о результате',
      'Товаров: {v0}',
      for (final c in ProductCollection.all) ...[c.title, c.subtitle],
    ];
    for (final s in texts) {
      expect(translationsEn[s], isNotNull, reason: 'en: $s');
      expect(translationsKk[s], isNotNull, reason: 'kk: $s');
    }
  });

  testWidgets('a collection on the home screen opens the catalog with it', (
    t,
  ) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(() => t.runAsync(h.close));
    await t.runAsync(() => UserRepository(h).setCurrentUser(1));
    await t.pumpWidget(CosmetixApp(helper: h));
    await pumpUntil(t, find.text('Кабинет'));
    await _settle(t);

    final card = find.byKey(const Key('home-collection-free_of'));
    await t.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _settle(t);
    expect(find.text('Подборки по составу'), findsOneWidget);
    for (final c in ProductCollection.all) {
      expect(find.byKey(Key('home-collection-${c.key}')), findsOneWidget);
    }
    await t.tap(card);
    await _settle(t);
    // the screen is named after the shelf, its filter is shown and removable
    expect(find.text('Без отдушки и спирта'), findsWidgets);
    expect(find.text('Без отдушки'), findsOneWidget);
    expect(
      find.text('Без ароматических аллергенов (список ЕС)'),
      findsOneWidget,
    );
    expect(find.text('Ничего не найдено'), findsNothing);
  });
}
