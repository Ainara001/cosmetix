import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/database/catalog_data.dart';
import 'package:cosmetix/database/database_helper.dart';

/// Catalog fixes of 2026-12-03: the Pomelo Skin tint has the name of its real
/// line, and palettes whose composition is the list of the whole line say so.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  const newName = 'THE Juicy Lasting Tint 01 Pomelo Skin';
  const oldName = 'Juicy Lasting Tint 01 Pomelo Skin';

  test(
    'the catalog: the renamed tint and the line-wide compositions',
    () async {
      final c = await CatalogData.load();
      final tint = c.products.singleWhere((p) => p.name == newName);
      expect(tint.previousName, oldName);
      final noted = c.products
          .where((p) => p.inciNote != null)
          .map((p) => p.name);
      expect(
        noted,
        unorderedEquals([
          'Better Than Palette 02 Mahogany Garden',
          'Better Than Palette 03 Rosebud Garden',
          'Better Than Palette 07 Berry Fuchsia Garden',
          // compositions from a maker's page for another country
          'Dercos Anti-Dandruff Shampoo Normal to Oily Hair',
          'Chroma Absolu Bain Riche Chroma Respect Shampoo',
          // face care of DB v29: the brand's US or international list
          'Wonder Releaf Centella Cream Unscented',
          'Daily Purifying Treatment Toner',
          'Soondy Centella Asiatica Essence',
          '345 Relief Cream',
          'Atobarrier 365 Cream',
          'Dual Barrier Creamy Toner',
          'PDRN Pink Collagen Capsule Cream',
          // hair conditioners of DB v31: the brand's Canadian or US list
          'Curl Enhancing Conditioner',
          'Hydrating Conditioner',
          'Frizz Control Conditioner',
          'Extra Volume Conditioner',
          'Chroma Absolu Fondant Cica Chroma Conditioner',
          'Curl Manifesto Fondant Hydratation Essentielle Conditioner',
          // curl care and a hydrating shampoo of DB v32, same sources
          'Curl Enhancing Shampoo',
          'Curl Defining Cream',
          'Curl Manifesto Bain Hydratation Douceur Shampoo',
          'Curl Manifesto Crème De Jour Fondamentale Hair Cream',
          'Hydrating Shampoo',
        ]),
      );
    },
  );

  test('a v24 database renames the tint in place and gets the notes', () async {
    final dir = await Directory.systemTemp.createTemp('cx_v25');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    final id = (await db.query(
      'products',
      where: 'name = ?',
      whereArgs: [newName],
    )).single['id'];
    // back to the v24 state: the old name, no notes
    await db.update(
      'products',
      {'name': oldName},
      where: 'id = ?',
      whereArgs: [id],
    );
    await db.update('products', {'inci_note': null});
    final count = (await db.query('products')).length;
    await db.setVersion(24);
    await a.close();

    final b = DatabaseHelper(path: path);
    final db2 = await b.database;
    expect(await db2.getVersion(), DatabaseHelper.dbVersion);
    final row = (await db2.query(
      'products',
      where: 'id = ?',
      whereArgs: [id],
    )).single;
    expect(row['name'], newName); // the same row: favourites and cart stay
    expect((await db2.query('products')).length, count); // nothing added
    final notes = await db2.query('products', where: 'inci_note IS NOT NULL');
    expect(notes, hasLength(23));
    await b.close();
  });
}
