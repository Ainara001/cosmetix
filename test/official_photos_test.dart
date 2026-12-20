import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/database/catalog_data.dart';
import 'package:cosmetix/database/database_helper.dart';

/// DB v30 (2026-12-20): ten products that showed a generic photo of other
/// products (bottle.jpg, cream.jpg) get the pack shot from the brand's own
/// product page.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  const photos = {
    'Moroccanoil|Moroccanoil Treatment Original': 39,
    'Vichy|Dercos Anti-Dandruff Shampoo Normal to Oily Hair': 40,
    'Kérastase|Chroma Absolu Bain Riche Chroma Respect Shampoo': 41,
    'Purito|Wonder Releaf Centella Cream Unscented': 42,
    'AXIS-Y|Daily Purifying Treatment Toner': 43,
    'Mixsoon|Soondy Centella Asiatica Essence': 44,
    'Dr.Althea|345 Relief Cream': 45,
    'Aestura|Atobarrier 365 Cream': 46,
    'Celimax|Dual Barrier Creamy Toner': 47,
    'Medicube|PDRN Pink Collagen Capsule Cream': 48,
  };

  test('each photo exists and its credit names the product page', () async {
    final byKey = (await CatalogData.load()).byKey;
    final credits = File('assets/products/CREDITS.txt').readAsStringSync();
    for (final e in photos.entries) {
      final p = byKey[e.key]!;
      expect(p.photo, 'assets/products/${e.value}.jpg', reason: e.key);
      expect(File(p.photo!).existsSync(), isTrue, reason: e.key);
      final line = credits
          .split('\n')
          .singleWhere((l) => l.startsWith('${e.value}.jpg '));
      expect(line.trim(), endsWith(p.sourceUrl), reason: e.key);
    }
  });

  test('every real catalog product now has its own photo', () async {
    final c = await CatalogData.load();
    for (final p in c.products.where((p) => !p.demo)) {
      expect(p.photo, isNotNull, reason: p.key);
    }
  });

  test(
    'a v29 database gets the photos, other products stay as they were',
    () async {
      final dir = await Directory.systemTemp.createTemp('cx_v30');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/c.db';
      final a = DatabaseHelper(path: path);
      final db = await a.database;
      final byKey = (await CatalogData.load()).byKey;
      // back to the v29 state: the generic picture kind only
      for (final k in photos.keys) {
        final [brand, name] = k.split('|');
        await db.update(
          'products',
          {'art': byKey[k]!.art},
          where: 'brand = ? AND name = ?',
          whereArgs: [brand, name],
        );
      }
      final others = {
        for (final r in await db.query(
          'products',
          columns: ['id', 'brand', 'name', 'art'],
        ))
          if (!photos.containsKey('${r['brand']}|${r['name']}'))
            r['id']: r['art'],
      };
      await db.setVersion(29);
      await a.close();

      final b = DatabaseHelper(path: path);
      addTearDown(b.close);
      final db2 = await b.database;
      expect(await db2.getVersion(), DatabaseHelper.dbVersion);
      for (final e in photos.entries) {
        final [brand, name] = e.key.split('|');
        final art = (await db2.query(
          'products',
          columns: ['art'],
          where: 'brand = ? AND name = ?',
          whereArgs: [brand, name],
        )).single['art'];
        expect(art, endsWith('|assets/products/${e.value}.jpg'), reason: e.key);
      }
      for (final r in await db2.query('products', columns: ['id', 'art'])) {
        if (others.containsKey(r['id'])) {
          expect(r['art'], others[r['id']], reason: '${r['id']}');
        }
      }
    },
  );
}
