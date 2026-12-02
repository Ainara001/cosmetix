import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_theme.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/providers/ai_provider.dart';
import 'package:cosmetix/providers/cart_provider.dart';
import 'package:cosmetix/providers/nav_provider.dart';
import 'package:cosmetix/repositories/cart_repository.dart';
import 'package:cosmetix/repositories/settings_repository.dart';
import 'package:cosmetix/routes/route_args.dart';
import 'package:cosmetix/screens/beauty/beauty_photo_screen.dart';
import 'package:cosmetix/services/ai/ai_config.dart';
import 'package:cosmetix/services/color_test_service.dart';

/// Under 18 or age not given: the photo step is replaced by an explanation.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  const args = BeautyPhotoArgs(
    color: ColorTestResult(
      colorType: 'Лето',
      undertone: 'Холодный',
      skinTone: 'Светлый',
    ),
    skinType: SkinType.dry,
    concerns: {SkinConcern.dryness},
  );

  // the age can change while the screen is open (the year is given in the profile)
  int? age;

  Future<void> open(WidgetTester t, int? startAge) async {
    age = startAge;
    t.view.physicalSize = const Size(1080, 4200);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final helper = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(() => t.runAsync(helper.close));
    final ai = AiProvider(
      SettingsRepository(helper),
      initial: const AiConfig(baseUrl: 'http://127.0.0.1:1'),
    );
    ai.status = AiStatus.online; // no network in this test
    ai.ageSource = () => age;
    addTearDown(() => age = null);
    ai.photoAnalysis =
        true; // the server accepts photos: only the age is tested
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AiProvider>.value(value: ai),
          ChangeNotifierProvider(create: (_) => NavProvider()),
          ChangeNotifierProvider(
            create: (_) => CartProvider(CartRepository(helper)),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const BeautyPhotoScreen(args: args),
          routes: {
            AppRoutes.editProfile: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () {
                  age = 30; // the person saved a year of birth
                  Navigator.of(ctx).pop();
                },
                child: const Text('PROFILE'),
              ),
            ),
          },
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
  }

  testWidgets('a minor sees the age explanation and no camera buttons', (
    t,
  ) async {
    await open(t, 16);
    expect(find.text('Анализ по фото доступен с 18 лет'), findsOneWidget);
    expect(find.text('Сделать фото', skipOffstage: false), findsNothing);
    expect(find.text('Выбрать из галереи', skipOffstage: false), findsNothing);
    expect(find.textContaining('Укажите год рождения'), findsNothing);
  });

  testWidgets('an unknown age is asked to state the year of birth', (t) async {
    await open(t, null);
    expect(find.text('Анализ по фото доступен с 18 лет'), findsOneWidget);
    expect(find.textContaining('Укажите год рождения'), findsOneWidget);
    expect(find.text('Сделать фото', skipOffstage: false), findsNothing);
  });

  testWidgets('an adult gets the normal photo step', (t) async {
    await open(t, 30);
    expect(find.text('Анализ по фото доступен с 18 лет'), findsNothing);
    expect(find.text('Сделать фото', skipOffstage: false), findsOneWidget);
  });

  testWidgets('an unknown age can give the year right from the photo step', (
    t,
  ) async {
    await open(t, null);
    expect(find.byKey(const Key('photo-age-give-year')), findsOneWidget);
    await t.tap(find.byKey(const Key('photo-age-give-year')));
    await t.pumpAndSettle();
    await t.tap(find.text('PROFILE'));
    await t.pumpAndSettle();
    // back on the photo step, now open
    expect(find.text('Анализ по фото доступен с 18 лет'), findsNothing);
    expect(find.text('Сделать фото', skipOffstage: false), findsOneWidget);
  });

  testWidgets('a minor gets no button to change the year', (t) async {
    await open(t, 16);
    expect(find.byKey(const Key('photo-age-give-year')), findsNothing);
  });
}
