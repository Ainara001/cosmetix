import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/repositories/user_repository.dart';

/// DB v21: the skin colour (three numbers and a date) is stored per user, the
/// photo never; an older database gets the columns and keeps its data.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('save, read and forget the skin colour', () async {
    final h = DatabaseHelper(path: inMemoryDatabasePath);
    addTearDown(h.close);
    final users = UserRepository(h);
    expect(await users.skinColour(1), isNull);
    await users.saveSkinColour(1, 66.1, 11.2, 17.3);
    final s = await users.skinColour(1);
    expect(s!.l, 66.1);
    expect(s.a, 11.2);
    expect(s.b, 17.3);
    await users.forgetSkinColour(1);
    expect(await users.skinColour(1), isNull);
  });

  test('a v20 database is upgraded to v21 and keeps the user', () async {
    final dir = await Directory.systemTemp.createTemp('cx_v21');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    final before = (await db.query('users')).length;
    for (final c in ['skin_lab_l', 'skin_lab_a', 'skin_lab_b', 'skin_lab_at']) {
      await db.execute('ALTER TABLE users DROP COLUMN $c');
    }
    await db.execute('PRAGMA user_version = 20');
    await a.close();
    final b = DatabaseHelper(path: path);
    final db2 = await b.database;
    expect((await db2.query('users')).length, before);
    expect(await UserRepository(b).skinColour(1), isNull);
    await UserRepository(b).saveSkinColour(1, 60, 10, 15);
    expect((await UserRepository(b).skinColour(1))!.l, 60);
    await b.close();
  });
}
