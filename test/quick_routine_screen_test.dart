import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/app.dart';
import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/database/seed_data.dart';
import 'package:cosmetix/models/beauty_profile.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'widget_test.dart' show pumpUntil;

/// "Routine in a minute" from the first question to the routines: the answers
/// reach the profile and a curly-hair answer brings a curl conditioner.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('five answers, saved to the profile, then the routines', (
    t,
  ) async {
    t.view.physicalSize = const Size(1080, 2200);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final helper = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(() => t.runAsync(helper.close));
    await t.pumpWidget(CosmetixApp(helper: helper));
    await pumpUntil(t, find.text('Добро пожаловать'));
    await t.enterText(find.byType(TextFormField).at(0), SeedData.demoEmail);
    await t.enterText(find.byType(TextFormField).at(1), SeedData.demoPassword);
    await t.tap(find.byType(ElevatedButton).first);
    await pumpUntil(t, find.byKey(const Key('home-quick-routine')));
    await settle(t);

    await t.ensureVisible(find.byKey(const Key('home-quick-routine')));
    await t.tap(find.byKey(const Key('home-quick-routine')));
    await settle(t);
    expect(find.text('Вопрос 1 из 5'), findsOneWidget);

    for (final answer in [
      'Комбинированная',
      'Ничего особенного',
      'Лучше без отдушки',
      'Кудрявые',
      'Пропустить',
    ]) {
      await t.tap(find.text(answer));
      await settle(t);
    }
    await pumpUntil(t, find.byKey(const Key('quick-routine-result')));

    final user = await t.runAsync(() => UserRepository(helper).getById(1));
    expect(user!.skinType, 'Комбинированная');
    expect(user.beautyProfile.hairTexture, HairTexture.curly);
    expect(user.preferences, contains(Preferences.fragranceFree));

    // the hair routine is at the end of the list: scroll down to it
    await t.scrollUntilVisible(
      find.text('Готово'),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('quick-routine-result')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(t);

    // the hair routine: a shampoo, then a conditioner its maker names for curls
    final keys = t
        .widgetList<KeyedSubtree>(find.byType(KeyedSubtree))
        .map((w) => w.key)
        .whereType<ValueKey<String>>()
        .map((k) => k.value)
        .where((k) => k.startsWith('quick-routine-Волосы-'))
        .toList();
    expect(keys.first, startsWith('quick-routine-Волосы-shampoo-'));
    final conditioner = keys.singleWhere(
      (k) => k.startsWith('quick-routine-Волосы-condition-'),
    );
    final id = int.parse(conditioner.split('-').last);
    final name = await t.runAsync(
      () async => (await (await helper.database).query(
        'products',
        where: 'id = ?',
        whereArgs: [id],
      )).single['name'],
    );
    expect(name, contains('Curl'));
    expect(AppRoutes.quickRoutine, '/quick-routine');
  });
}
