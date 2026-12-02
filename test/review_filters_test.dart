import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_theme.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/providers/auth_provider.dart';
import 'package:cosmetix/providers/cart_provider.dart';
import 'package:cosmetix/providers/nav_provider.dart';
import 'package:cosmetix/repositories/cart_repository.dart';
import 'package:cosmetix/providers/reviews_provider.dart';
import 'package:cosmetix/repositories/review_repository.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/screens/product/reviews_screen.dart';

/// Reviews: the bundled examples are labelled and not counted, reviews keep
/// the author's skin type and undertone, and can be sorted worst first and
/// filtered by "my skin type". All data here is TEST DATA.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  late DatabaseHelper h;
  setUp(() async {
    h = DatabaseHelper(path: inMemoryDatabasePath);
    await h.database;
  });
  tearDown(() => h.close());

  Future<int> productWithDemo() async {
    final db = await h.database;
    return (await db.rawQuery(
          "SELECT product_id FROM reviews WHERE origin = 'demo' LIMIT 1",
        )).single['product_id']!
        as int;
  }

  test(
    'the bundled reviews are examples: labelled, not in the average',
    () async {
      final db = await h.database;
      final all = await db.query('reviews');
      expect(all, isNotEmpty);
      expect(all.every((r) => r['origin'] == 'demo'), isTrue);
      final p = ReviewsProvider(ReviewRepository(h), await productWithDemo());
      await p.load();
      expect(p.reviews.every((r) => r.isDemo), isTrue);
      expect(p.real, isEmpty);
      expect(p.average, 0);
    },
  );

  test(
    'sort worst first, filter by skin type, average of people only',
    () async {
      final id = await productWithDemo();
      final repo = ReviewRepository(h);
      await repo.add(
        productId: id,
        userId: 1,
        author: 'TEST A',
        rating: 2,
        body: 'test',
        skinType: SkinType.oily,
        undertone: Undertone.warm,
      );
      await repo.add(
        productId: id,
        userId: 1,
        author: 'TEST B',
        rating: 5,
        body: 'test',
        skinType: SkinType.dry,
      );
      final p = ReviewsProvider(repo, id);
      await p.load();
      expect(p.real.map((r) => r.author), containsAll(['TEST A', 'TEST B']));
      expect(p.average, 3.5); // the examples are not counted
      p.setSort(ReviewSort.worstFirst);
      expect(p.visible.first.rating, lessThanOrEqualTo(p.visible.last.rating));
      p.setSort(ReviewSort.bestFirst);
      expect(p.visible.first.rating, 5);
      p.setFilter(skin: SkinType.oily);
      expect(p.visible.map((r) => r.author), ['TEST A']);
      expect(p.visible.single.undertone, Undertone.warm);
      p.setFilter(tone: Undertone.cool);
      expect(p.visible, isEmpty);
    },
  );

  test('a v23 database: reviews without an author become examples', () async {
    final dir = await Directory.systemTemp.createTemp('cx_v24');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    // undo v24 by hand: the columns stay, the marks go
    await db.execute("UPDATE reviews SET origin = 'user'");
    await db.insert('reviews', {
      'product_id': 1,
      'user_id': 1,
      'author': 'TEST person',
      'rating': 4,
      'body': 'test',
      'created_at': 1,
    });
    await db.setVersion(23);
    await a.close();
    final b = DatabaseHelper(path: path);
    final db2 = await b.database;
    expect(await db2.getVersion(), DatabaseHelper.dbVersion);
    final rows = await db2.query('reviews');
    for (final r in rows) {
      expect(r['origin'], r['user_id'] == null ? 'demo' : 'user');
    }
    await b.close();
  });

  testWidgets('the screen: example label, sort chips, my skin type filter', (
    t,
  ) async {
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final id = (await t.runAsync(productWithDemo))!;
    final users = UserRepository(h);
    await t.runAsync(() async {
      final db = await h.database;
      await db.update('users', {
        'skin_type': SkinType.oily.label,
        'undertone': Undertone.warm.label,
      }, where: 'id = 1');
      await users.setCurrentUser(1);
    });
    final auth = AuthProvider(users);
    await t.runAsync(auth.restoreSession);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ReviewRepository>.value(value: ReviewRepository(h)),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(create: (_) => NavProvider()),
          ChangeNotifierProvider(
            create: (_) => CartProvider(CartRepository(h)),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReviewsScreen(productId: id),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await t.pump();
    }
    expect(
      find.text('Пример отзыва из демо-данных, не отзыв покупателя'),
      findsWidgets,
    );
    expect(find.byKey(const Key('review-sort-worstFirst')), findsOneWidget);
    expect(find.text('Мой тип кожи: Жирная'), findsOneWidget);
    expect(find.text('Мой подтон: Тёплый'), findsOneWidget);
    // no example has a skin type: the filter leaves nothing and says why
    await t.tap(find.byKey(const Key('review-filter-skin')));
    await t.pump();
    expect(find.text('Нет отзывов людей с таким профилем'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
