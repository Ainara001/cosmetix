import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/app.dart';
import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'widget_test.dart' show pumpUntil;

/// The comparison in the app: add two products from their pages, open the
/// comparison, see the differences; the price is not compared without a
/// verified one.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  Future<void> settle(WidgetTester t, [int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('two products from their pages, then the comparison', (t) async {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(() => t.runAsync(h.close));
    await t.runAsync(() => UserRepository(h).setCurrentUser(1));
    await t.pumpWidget(CosmetixApp(helper: h));
    await pumpUntil(t, find.text('Кабинет'));
    await settle(t);
    final db = await t.runAsync(() => h.database);
    Future<int> idOf(String name) async =>
        (await t.runAsync(
              () => db!.query(
                'products',
                columns: ['id'],
                where: 'name = ?',
                whereArgs: [name],
              ),
            ))!.single['id']!
            as int;
    final a = await idOf('Niacinamide 10% + Zinc 1%');
    final b = await idOf('BHA Blackhead Power Liquid');
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    for (final id in [a, b]) {
      nav.pushNamed(AppRoutes.product, arguments: id);
      await settle(t, 10);
      await t.ensureVisible(find.byKey(const Key('compare-toggle')));
      await t.tap(find.byKey(const Key('compare-toggle')));
      await settle(t, 2);
      if (id == b) break;
      nav.pop();
      await settle(t, 4);
    }
    expect(find.text('В сравнении (2/3)'), findsOneWidget);
    await t.tap(find.byKey(const Key('compare-open')));
    await settle(t, 8);
    expect(find.byKey(const Key('compare-notes')), findsOneWidget);
    expect(find.byKey(Key('compare-item-$a')), findsOneWidget);
    expect(find.byKey(Key('compare-item-$b')), findsOneWidget);
    // a shared active and a unique one are named
    expect(find.textContaining('Общее у всех'), findsOneWidget);
    expect(find.textContaining('Только в'), findsWidgets);
    // removing one leaves too few to compare
    await t.tap(find.byKey(Key('compare-remove-$b')));
    await settle(t, 2);
    expect(find.textContaining('сравнивать можно 2–3 товара'), findsOneWidget);
  });
}
