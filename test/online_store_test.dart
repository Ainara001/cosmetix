import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/database/seed_data.dart';
import 'package:cosmetix/database/store_data.dart';
import 'package:cosmetix/models/server_offer.dart';
import 'package:cosmetix/repositories/offer_sync_repository.dart';
import 'package:cosmetix/repositories/product_repository.dart';

/// An online shop (Kaspi) has no place on the map: it is not on the map, its
/// offers come from the server with the size they are for, and the price list
/// says "not on the map" instead of a made-up distance.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  final kaspi = StoreData.online.single;

  test('a fresh install has the online shop after the shops on the map', () async {
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(h.close);
    final db = await h.database;
    final rows = await db.query(
      'stores',
      where: 'name = ? AND address = ?',
      whereArgs: [kaspi.name, kaspi.address],
    );
    expect(rows, hasLength(1));
    expect(rows.single['id'], StoreData.stores.length + 1);
    expect(rows.single['lat'], isNull);
    // the map lists only shops with a position
    final onMap = await ProductRepository(h).getStores();
    expect(onMap.map((s) => s.name), isNot(contains(kaspi.name)));
    expect(onMap, hasLength(StoreData.stores.length));
  });

  test('a v22 database gets the online shop once, user data kept', () async {
    final dir = await Directory.systemTemp.createTemp('cx_v23');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    final users = (await db.query('users')).length;
    await db.delete(
      'stores',
      where: 'name = ? AND address = ?',
      whereArgs: [kaspi.name, kaspi.address],
    );
    await db.setVersion(22);
    await a.close();

    final b = DatabaseHelper(path: path);
    final db2 = await b.database;
    expect(await db2.getVersion(), DatabaseHelper.dbVersion);
    Future<int> count() async => (await db2.query(
      'stores',
      where: 'name = ? AND address = ?',
      whereArgs: [kaspi.name, kaspi.address],
    )).length;
    expect(await count(), 1);
    await SeedData.applyOnlineStores(db2); // idempotent
    expect(await count(), 1);
    expect((await db2.query('users')).length, users);
    await b.close();
  });

  test('a server offer of the online shop: stored with its size, no distance', () async {
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(h.close);
    final db = await h.database;
    final p = (await db.query('products', limit: 1)).single;
    // TEST DATA: not a real price
    final offer = ServerOffer.fromJson(
      jsonDecode(
            jsonEncode({
              'brand': p['brand'],
              'productName': p['name'],
              'storeName': kaspi.name,
              'storeAddress': kaspi.address,
              'city': 'Астана',
              'price': 4321,
              'availability': 'in_stock',
              'url': 'https://kaspi.kz/shop/p/test-1/',
              'urlKind': 'product',
              'volumeText': '100 мл',
              'variantText': '21',
              'source': 'TEST DATA',
              'method': 'manual_site',
              'checkedAt': DateTime.now().toUtc().toIso8601String(),
            }),
          )
          as Map<String, Object?>,
    );
    final applied = await OfferSyncRepository(h).apply([offer]);
    expect(applied.stored, 1);
    expect(applied.skippedUnknownStore, 0);
    final prices = await ProductRepository(h).getStorePrices(p['id']! as int);
    final k = prices.singleWhere((e) => e.storeName == kaspi.name);
    expect(k.price, 4321);
    expect(k.hasPosition, isFalse);
    expect(k.packText, '100 мл · 21');
    expect(k.distanceLabel, 'нет на карте');
    expect(k.sortDistance, greaterThan(1000000));
  });

  test('a too long size text makes the offer row invalid', () {
    expect(
      () => ServerOffer.fromJson({
        'brand': 'b',
        'productName': 'p',
        'storeName': 's',
        'storeAddress': 'a',
        'source': 'x',
        'method': 'manual_site',
        'checkedAt': DateTime.now().toUtc().toIso8601String(),
        'volumeText': 'x' * 61,
      }),
      throwsFormatException,
    );
  });
}
