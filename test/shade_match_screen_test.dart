import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_theme.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/providers/auth_provider.dart';
import 'package:cosmetix/providers/nav_provider.dart';
import 'package:cosmetix/repositories/foundation_shade_repository.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/screens/care/shade_match_screen.dart';
import 'package:cosmetix/services/skin_colour/colour_science.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  Future<DatabaseHelper> open(
    WidgetTester t, {
    Lab? skin,
    List<ComplexionInfo>? complexion,
  }) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(() => t.runAsync(h.close));
    final users = UserRepository(h);
    await t.runAsync(() => users.setCurrentUser(1));
    final auth = AuthProvider(users);
    await t.runAsync(auth.restoreSession);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DatabaseHelper>.value(value: h),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(create: (_) => NavProvider()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ShadeMatchScreen(skin: skin, complexion: complexion),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
    return h;
  }

  testWidgets('without a skin estimate: asks for the photo test, no guess', (
    t,
  ) async {
    await open(t);
    expect(find.byKey(const Key('shade-no-skin')), findsOneWidget);
    expect(find.byKey(const Key('shade-warning')), findsOneWidget);
  });

  testWidgets(
    'the shipped catalog: Missha shades have no colour, nothing is matched',
    (t) async {
      await open(t, skin: const Lab(66, 11, 17));
      await t.tap(find.text('Подобрать тон'));
      await t.pump();
      expect(find.byKey(const Key('shade-empty')), findsOneWidget);
      expect(
        find.text('Без измеренного цвета (не сравнивались): 2'),
        findsOneWidget,
      );
    },
  );

  testWidgets('TEST shades with a colour: cards with reasons, closest first', (
    t,
  ) async {
    FoundationShade shade(String code, double l, double a, double b) =>
        FoundationShade(
          code: code,
          name: null,
          colour: null,
          labL: l,
          labA: a,
          labB: b,
          colourStatus: 'measured_swatch',
          colourSource: 'test',
          undertone: null,
          depthLabel: null,
          sourceUrl: 'https://example.test',
          confidence: 'third_party',
        );
    await open(
      t,
      skin: const Lab(66, 11, 17),
      complexion: [
        ComplexionInfo(
          productId: 10,
          type: 'foundation',
          coverage: 'medium',
          finish: 'natural',
          spf: null,
          sourceUrl: 'https://example.test',
          checkedAt: null,
          confidence: 'third_party',
          note: null,
          shades: [shade('T1', 72, 11, 17), shade('T2', 66.3, 11, 17)],
        ),
      ],
    );
    await t.tap(find.text('Подобрать тон'));
    await t.pump();
    final first = t.getTopLeft(find.byKey(const Key('shade-match-10-T2'))).dy;
    final second = t.getTopLeft(find.byKey(const Key('shade-match-10-T1'))).dy;
    expect(first, lessThan(second));
    expect(find.textContaining('Светлее вашей кожи'), findsOneWidget);
    expect(
      find.textContaining('Покрытие по данным источника: Среднее'),
      findsNWidgets(2),
    );
    expect(find.textContaining('%'), findsNothing);
  });
}
