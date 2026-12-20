import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/database/catalog_data.dart';
import 'package:cosmetix/database/database_helper.dart';

/// DB v29 (2026-12-20): seven face-care products of brands sold in Astana
/// (checked on so-me.kz), each with the composition from the brand's own page.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  const added = {
    'Purito|Wonder Releaf Centella Cream Unscented': 'purito.com',
    'AXIS-Y|Daily Purifying Treatment Toner': 'axis-y.com',
    'Mixsoon|Soondy Centella Asiatica Essence': 'mixsoon.us',
    'Dr.Althea|345 Relief Cream': 'doctoraltheaglobal.com',
    'Aestura|Atobarrier 365 Cream': 'aestura.com',
    'Celimax|Dual Barrier Creamy Toner': 'celimax.us',
    'Medicube|PDRN Pink Collagen Capsule Cream': 'medicube.us',
  };

  test('each one has its maker page, a composition note and nothing '
      'unconfirmed', () async {
    final c = await CatalogData.load();
    final byKey = c.byKey;
    for (final e in added.entries) {
      final p = byKey[e.key]!;
      expect(Uri.parse(p.sourceUrl).host, endsWith(e.value), reason: e.key);
      expect(p.inci, isNotEmpty, reason: e.key);
      expect(p.inciNote, contains('Казахстана'), reason: e.key);
      expect(p.addedInDbVersion, 29, reason: e.key);
      expect(p.category, 'Уход за лицом');
      expect(p.zone, 'Лицо');
      // no price or country without a source; the photo (DB v30) is the
      // pack shot of the same maker page (assets/products/CREDITS.txt)
      expect(p.price, 0, reason: e.key);
      expect(File(p.photo!).existsSync(), isTrue, reason: e.key);
      expect(p.country, isNull, reason: e.key);
    }
  });

  test('a v28 database gets them, with their notes, once', () async {
    final dir = await Directory.systemTemp.createTemp('cx_v29');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    // back to the v28 state: without the seven products
    for (final k in added.keys) {
      final [brand, name] = k.split('|');
      final id = (await db.query(
        'products',
        where: 'brand = ? AND name = ?',
        whereArgs: [brand, name],
      )).single['id'];
      for (final t in [
        'product_ingredients',
        'product_skin_types',
        'product_concerns',
        'product_tags',
        'product_color_types',
        'product_undertones',
      ]) {
        await db.delete(t, where: 'product_id = ?', whereArgs: [id]);
      }
      await db.delete('products', where: 'id = ?', whereArgs: [id]);
    }
    final before = (await db.query('products')).length;
    await db.setVersion(28);
    await a.close();

    final b = DatabaseHelper(path: path);
    addTearDown(b.close);
    final db2 = await b.database;
    expect(await db2.getVersion(), DatabaseHelper.dbVersion);
    expect((await db2.query('products')).length, before + 7);
    for (final k in added.keys) {
      final [brand, name] = k.split('|');
      final row = (await db2.query(
        'products',
        where: 'brand = ? AND name = ?',
        whereArgs: [brand, name],
      )).single;
      expect(row['inci_note'], isNotNull, reason: k);
      final skin = await db2.query(
        'product_tags',
        where: 'product_id = ?',
        whereArgs: [row['id']],
      );
      expect(skin, isNotEmpty, reason: k);
    }
  });
}
