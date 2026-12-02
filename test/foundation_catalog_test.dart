import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/database/catalog_data.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/database/foundation_shade_data.dart';
import 'package:cosmetix/repositories/foundation_shade_repository.dart';

/// The complexion catalog (DB v20): only facts with a source, no invented
/// shades or colours, user data kept by the migration.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  String file(List<Map<String, Object?>> shades, {String type = 'cushion'}) =>
      '''
{"products": [{"product": "Missha|Magic Cushion Moist Up", "type": "$type",
  "source_url": "https://example.test/p", "checked_at": "2026-12-02",
  "confidence": "third_party", "shades": ${_json(shades)}}]}''';

  Map<String, Object?> shade([Map<String, Object?> extra = const {}]) => {
    'code': 'No.21',
    'name': 'Light Beige',
    'source_url': 'https://example.test/p',
    'confidence': 'third_party',
    ...extra,
  };

  group('the data file refuses what is not backed by a source', () {
    test('a shade without colour is fine', () {
      final d = FoundationShadeData.parse(file([shade()]));
      expect(d.products.single.shades.single.colourStatus, 'missing');
    });

    test('a colour without a status or a source is refused', () {
      expect(
        () => FoundationShadeData.parse(
          file([
            shade({'rgb': '#E2C3A8'}),
          ]),
        ),
        throwsFormatException,
      );
      expect(
        () => FoundationShadeData.parse(
          file([
            shade({'rgb': '#E2C3A8', 'colour_status': 'manufacturer_swatch'}),
          ]),
        ),
        throwsFormatException,
      );
    });

    test('a "measured" colour needs Lab and a measurement reference', () {
      expect(
        () => FoundationShadeData.parse(
          file([
            shade({
              'rgb': '#E2C3A8',
              'colour_status': 'measured_swatch',
              'colour_source': 'lab',
            }),
          ]),
        ),
        throwsFormatException,
      );
      final ok = FoundationShadeData.parse(
        file([
          shade({
            'lab': [78.2, 6.1, 17.4],
            'colour_status': 'measured_swatch',
            'colour_source': 'own measurement',
            'measurement_ref': 'session-1/sample-21',
          }),
        ]),
      );
      expect(ok.products.single.shades.single.hasLab, isTrue);
    });

    test(
      'an undertone needs its source, a type must be known, codes are unique',
      () {
        expect(
          () => FoundationShadeData.parse(
            file([
              shade({'undertone': 'warm'}),
            ]),
          ),
          throwsFormatException,
        );
        expect(
          () => FoundationShadeData.parse(file([shade()], type: 'lipstick')),
          throwsFormatException,
        );
        expect(
          () => FoundationShadeData.parse(file([shade(), shade()])),
          throwsFormatException,
        );
      },
    );
  });

  test('the shipped file is valid and names only catalog products', () async {
    final d = FoundationShadeData.parse(
      File(FoundationShadeData.asset).readAsStringSync(),
    );
    final catalog = await CatalogData.load(
      (p) async => File(p).readAsStringSync(),
    );
    d.validateAgainst(catalog);
    // nothing is presented as measured until a physical sample was measured
    for (final p in d.products) {
      for (final s in p.shades) {
        expect(s.colourStatus, isNot('measured_swatch'), reason: s.code);
      }
    }
  });

  test(
    'a fresh install has the complexion product, without invented shades',
    () async {
      final h = DatabaseHelper(path: inMemoryDatabasePath);
      addTearDown(h.close);
      final all = await FoundationShadeRepository(h).all();
      expect(all, isNotEmpty);
      expect(all.first.type, 'cushion');
      // the range two retailers agree on; no colour is published, none is made up
      expect(all.first.shades.map((s) => s.code), ['No.21', 'No.23']);
      expect(all.first.shades.every((s) => s.colour == null), isTrue);
      expect(all.first.confidence, 'third_party');
      expect(all.expand((p) => p.measured), isEmpty);
    },
  );

  test('the database refuses a colour without a source', () async {
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(h.close);
    final db = await h.database;
    expect(
      () => db.insert('foundation_shades', {
        'product_id': 1,
        'shade_code': 'X',
        'colour': 0xFFE2C3A8,
        'colour_status': 'manufacturer_swatch',
        'source_url': 'https://example.test',
        'confidence': 'third_party',
      }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('a v19 database is upgraded to v20 and keeps the user data', () async {
    final dir = await Directory.systemTemp.createTemp('cx_v20');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    await db.insert('favorites', {
      'user_id': 1,
      'product_id': 2,
      'created_at': 1,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    final favBefore = (await db.query('favorites')).length;
    await db.execute('DROP TABLE foundation_shades');
    await db.execute('DROP TABLE complexion_products');
    await db.execute('PRAGMA user_version = 19');
    await a.close();

    final b = DatabaseHelper(path: path);
    final db2 = await b.database;
    expect((await db2.query('favorites')).length, favBefore);
    expect(await FoundationShadeRepository(b).all(), isNotEmpty);
    expect(
      (await db2.rawQuery('PRAGMA user_version')).single.values.single,
      DatabaseHelper.dbVersion,
    );
    await b.close();
  });
}

String _json(Object o) => jsonEncode(o);
