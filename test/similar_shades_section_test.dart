import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_theme.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/features/virtual_makeup/virtual_makeup.dart';
import 'package:cosmetix/screens/product/similar_shades_section.dart';

/// TEST shades (made-up colours) for the section.
class _Catalog implements TryOnCatalog {
  _Catalog(this.items);
  final List<TryOnItem> items;

  @override
  Future<TryOnItem?> item(int productId) async =>
      items.where((i) => i.productId == productId).firstOrNull;

  @override
  Future<List<TryOnItem>> all(MakeupZone kind) async =>
      items.where((i) => i.kind == kind).toList();

  @override
  Future<List<TryOnItem>> sameLine(TryOnItem item) async => const [];

  @override
  Future<List<TryOnItem>> otherProducts(TryOnItem item) async => const [];
}

TryOnItem _lip(
  int id,
  String brand,
  int argb, {
  String status = 'manufacturer',
}) => TryOnItem(
  productId: id,
  brand: brand,
  name: 'TEST Lip $id',
  kind: MakeupZone.lips,
  lineKey: null,
  shadeCode: null,
  shadeName: null,
  colour: Color(argb),
  colourSource: 'test',
  status: status,
  finish: null,
  photo: null,
  price: 0,
  inStock: false,
);

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  Future<void> pump(WidgetTester t, Widget w, {DatabaseHelper? h}) async {
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      Provider<DatabaseHelper>.value(
        value: h ?? DatabaseHelper(path: inMemoryDatabasePath),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: w),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await t.pump();
    }
  }

  testWidgets('close shades of other brands are listed, closest first', (
    t,
  ) async {
    await pump(
      t,
      SimilarShadesSection(
        productId: 1,
        catalog: _Catalog([
          _lip(1, 'A', 0xFFB03A48),
          _lip(2, 'B', 0xFFA83045),
          _lip(3, 'C', 0xFFB23C4A),
          _lip(4, 'A', 0xFFB03A48), // same brand
          _lip(5, 'D', 0xFF3A6AB0), // far
        ]),
      ),
    );
    expect(find.byKey(const Key('similar-shades')), findsOneWidget);
    final c = t.getTopLeft(find.byKey(const Key('similar-shade-3'))).dy;
    final b = t.getTopLeft(find.byKey(const Key('similar-shade-2'))).dy;
    expect(c, lessThan(b));
    expect(find.byKey(const Key('similar-shade-4')), findsNothing);
    expect(find.byKey(const Key('similar-shade-5')), findsNothing);
    // manufacturer colours: no estimate note
    expect(find.byKey(const Key('similar-shades-approx')), findsNothing);
  });

  testWidgets('an estimated colour is said to be one', (t) async {
    await pump(
      t,
      SimilarShadesSection(
        productId: 1,
        catalog: _Catalog([
          _lip(1, 'A', 0xFFB03A48),
          _lip(2, 'B', 0xFFA83045, status: 'legacy_estimate'),
        ]),
      ),
    );
    expect(find.byKey(const Key('similar-shades-approx')), findsOneWidget);
  });

  testWidgets('the shipped catalog: no lip shade of another brand is within '
      'delta E00 10, so the section stays hidden', (t) async {
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(() => t.runAsync(h.close));
    final db = await t.runAsync(() => h.database);
    final id =
        (await t.runAsync(
              () => db!.query(
                'products',
                columns: ['id'],
                where: "name = 'Glasting Color Gloss'",
              ),
            ))!.single['id']!
            as int;
    await pump(t, SimilarShadesSection(productId: id), h: h);
    expect(find.byKey(const Key('similar-shades')), findsNothing);
  });
}
