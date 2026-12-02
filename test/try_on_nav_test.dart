import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_theme.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/providers/cart_provider.dart';
import 'package:cosmetix/providers/nav_provider.dart';
import 'package:cosmetix/repositories/cart_repository.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'package:cosmetix/widgets/app_bottom_nav.dart';

/// The try-on circle in the middle of the bottom bar opens the try-on, once.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  testWidgets('the try-on circle opens the try-on and not twice', (t) async {
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(h.close);
    var opened = 0;
    Route<dynamic> route(RouteSettings s) => MaterialPageRoute<dynamic>(
      settings: s,
      builder: (_) {
        if (s.name == AppRoutes.virtualMakeup) opened++;
        return Scaffold(
          body: Text(s.name == AppRoutes.virtualMakeup ? 'TRY-ON' : 'HOME'),
          bottomNavigationBar: const AppBottomNav(),
        );
      },
    );
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => NavProvider()),
          ChangeNotifierProvider(
            create: (_) => CartProvider(CartRepository(h)),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          onGenerateRoute: route,
          initialRoute: '/',
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Примерка'), findsOneWidget);
    // the four tabs are still there
    for (final label in ['Главная', 'Корзина', 'ИИ Чат', 'Кабинет']) {
      expect(find.text(label), findsOneWidget);
    }
    await t.tap(find.byKey(const Key('nav-try-on')));
    await t.pumpAndSettle();
    expect(find.text('TRY-ON'), findsOneWidget);
    expect(opened, 1);
    await t.tap(find.byKey(const Key('nav-try-on')));
    await t.pumpAndSettle();
    expect(opened, 1);
  });

  testWidgets('five items: the bar is not taller at a large font', (t) async {
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(h.close);
    Future<double> heightAt(double scale) async {
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => NavProvider()),
            ChangeNotifierProvider(
              create: (_) => CartProvider(CartRepository(h)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(375, 667),
                textScaler: TextScaler.linear(scale),
              ),
              child: const Scaffold(bottomNavigationBar: AppBottomNav()),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      return t.getSize(find.byType(AppBottomNav)).height;
    }

    final normal = await heightAt(1.0);
    expect(await heightAt(2.0), normal);
  });
}
