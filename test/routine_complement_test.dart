import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/recommendation.dart';
import 'package:cosmetix/repositories/product_repository.dart';
import 'package:cosmetix/repositories/safety_repository.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/services/recommendation_service.dart';
import 'package:cosmetix/services/routine_checks.dart';
import 'package:cosmetix/services/routine_complement.dart';

/// "Goes with your care", the quick routine and the hair texture (DB v31):
/// one product per neighbouring step, never a product whose actives clash,
/// and a curl conditioner lifted only for the hair its maker names.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late DatabaseHelper h;
  setUp(() async {
    h = DatabaseHelper(path: inMemoryDatabasePath);
    await h.database;
  });
  tearDown(() => h.close());

  Future<List<Recommendation>> rankFor(int userId) async {
    final reco = RecommendationService(
      ProductRepository(h),
      SafetyRepository(h),
      UserRepository(h),
    );
    final ctx = await reco.loadContext(userId);
    return RecommendationService.rank(
      candidates: ctx.candidates,
      profile: ctx.profile,
      blacklist: ctx.blacklist,
      history: ctx.history,
      now: DateTime(2026, 12, 20),
    );
  }

  Product byName(List<Recommendation> all, String name) =>
      all.singleWhere((r) => r.product.name == name).product;

  test('the step is read from the category and the name', () async {
    final all = await rankFor(1);
    const expected = {
      'Chroma Absolu Bain Riche Chroma Respect Shampoo': CareStep.shampoo,
      'Curl Enhancing Conditioner': CareStep.condition,
      'Chroma Absolu Fondant Cica Chroma Conditioner': CareStep.condition,
      'Moroccanoil Treatment Original': CareStep.hairCare,
      'Low pH Good Morning Gel Cleanser': CareStep.cleanse,
      'Advanced Snail 96 Mucin Power Essence': CareStep.tone,
      'PDRN Pink Collagen Capsule Cream': CareStep.moisturize,
      'Relief Sun: Rice + Probiotics SPF50+': CareStep.protect,
    };
    for (final e in expected.entries) {
      expect(
        RoutineComplement.stepOf(byName(all, e.key)),
        e.value,
        reason: e.key,
      );
    }
    // makeup is not a care step
    expect(
      RoutineComplement.stepOf(byName(all, 'Magic Cushion Moist Up')),
      isNull,
    );
  });

  test('a curly profile gets a curl conditioner after a shampoo', () async {
    await UserRepository(
      h,
    ).updateBeauty(1, hairTexture: HairTexture.curly.label);
    expect(
      (await UserRepository(h).getById(1))!.beautyProfile.hairTexture,
      HairTexture.curly,
    );
    final all = await rankFor(1);
    final shampoo = byName(
      all,
      'Chroma Absolu Bain Riche Chroma Respect Shampoo',
    );
    final picks = RoutineComplement.forProduct(shampoo, all);
    expect(picks.first.step, CareStep.condition);
    expect(picks.first.product.name, contains('Curl'));
    expect(
      picks.first.recommendation.reasons.map((r) => r.type),
      contains(MatchReasonType.hairTexture),
    );
    // only the products whose makers name curly hair get the reason
    final withReason = {
      for (final r in all)
        if (r.reasons.any((m) => m.type == MatchReasonType.hairTexture))
          r.product.name,
    };
    expect(withReason, {
      'Curl Enhancing Conditioner',
      'Curl Manifesto Fondant Hydratation Essentielle Conditioner',
      'Curl Enhancing Shampoo',
      'Curl Defining Cream',
      'Curl Manifesto Bain Hydratation Douceur Shampoo',
      'Curl Manifesto Crème De Jour Fondamentale Hair Cream',
    });
    // the hair routine of a curly profile: a curl shampoo, a curl conditioner
    final hair = RoutineComplement.routine(RoutineComplement.hair, all);
    expect(hair.map((k) => k.step), RoutineComplement.hair);
    for (final k in hair) {
      expect(
        k.recommendation.reasons.map((r) => r.type),
        contains(MatchReasonType.hairTexture),
        reason: k.product.name,
      );
    }
    // after a curl conditioner: a curl shampoo and a leave-in curl cream
    final after = RoutineComplement.forProduct(
      byName(all, 'Curl Enhancing Conditioner'),
      all,
    );
    expect(after.map((k) => k.step), [CareStep.shampoo, CareStep.hairCare]);
    for (final k in after) {
      expect(k.product.name, contains('Curl'), reason: k.step.name);
    }
  });

  test('a v31 database gets the curl care and the hydrating shampoo', () async {
    const added = [
      'Curl Enhancing Shampoo',
      'Curl Defining Cream',
      'Curl Manifesto Bain Hydratation Douceur Shampoo',
      'Curl Manifesto Crème De Jour Fondamentale Hair Cream',
      'Hydrating Shampoo',
    ];
    final dir = await Directory.systemTemp.createTemp('cx_v32');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    final ids = [
      for (final n in added)
        (await db.query(
              'products',
              columns: ['id'],
              where: 'name = ?',
              whereArgs: [n],
            )).single['id']!
            as int,
    ];
    for (final t in [
      'product_ingredients',
      'product_prices',
      'product_concerns',
      'product_color_types',
      'product_traits',
    ]) {
      try {
        await db.delete(t, where: 'product_id IN (${ids.join(',')})');
      } on DatabaseException {
        // a table this schema does not have
      }
    }
    await db.delete('products', where: 'id IN (${ids.join(',')})');
    final before = (await db.query('products')).length;
    await db.setVersion(31);
    await a.close();

    final b = DatabaseHelper(path: path);
    addTearDown(b.close);
    final db2 = await b.database;
    expect(await db2.getVersion(), DatabaseHelper.dbVersion);
    expect((await db2.query('products')).length, before + 5);
    for (final n in added) {
      final row = (await db2.query(
        'products',
        where: 'name = ?',
        whereArgs: [n],
      )).single;
      expect(row['category'], 'Волосы', reason: n);
      expect(row['inci_note'], isNotNull, reason: n);
    }
  });

  test('straight hair gets no texture reason at all', () async {
    await UserRepository(
      h,
    ).updateBeauty(1, hairTexture: HairTexture.straight.label);
    final all = await rankFor(1);
    for (final r in all) {
      expect(
        r.reasons.map((m) => m.type),
        isNot(contains(MatchReasonType.hairTexture)),
        reason: r.product.name,
      );
    }
  });

  test('no pick clashes with the open product', () async {
    final all = await rankFor(1);
    for (final r in all) {
      final picks = RoutineComplement.forProduct(r.product, all);
      final step = RoutineComplement.stepOf(r.product);
      if (step == null) {
        expect(picks, isEmpty, reason: r.product.name);
        continue;
      }
      expect(picks.length, lessThanOrEqualTo(3));
      for (final k in picks) {
        expect(k.product.id, isNot(r.product.id));
        expect(k.step, isNot(step), reason: r.product.name);
        expect(
          ActiveRules.check([
            RoutineItem.fromProduct(r.product),
            RoutineItem.fromProduct(k.product),
          ]),
          isEmpty,
          reason: '${r.product.name} + ${k.product.name}',
        );
      }
    }
  });

  test('the quick routines: one product per step, no clash inside', () async {
    final all = await rankFor(1);
    for (final steps in [
      RoutineComplement.morning,
      RoutineComplement.evening,
      RoutineComplement.hair,
    ]) {
      final picks = RoutineComplement.routine(steps, all);
      // the real catalog has a product for every step
      expect(picks.map((k) => k.step), steps);
      for (final k in picks) {
        expect(RoutineComplement.stepOf(k.product), k.step);
      }
      expect(
        ActiveRules.check([
          for (final k in picks) RoutineItem.fromProduct(k.product),
        ]),
        isEmpty,
      );
    }
  });

  test(
    'a v30 database gets the hair texture column and the 6 conditioners',
    () async {
      final dir = await Directory.systemTemp.createTemp('cx_v31');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/c.db';
      final a = DatabaseHelper(path: path);
      final db = await a.database;
      // back to the v30 state: no column, no conditioners
      await db.execute('ALTER TABLE users DROP COLUMN hair_texture');
      final ids = [
        for (final r in await db.query(
          'products',
          columns: ['id'],
          where: "name LIKE '%Conditioner'",
        ))
          r['id']! as int,
      ];
      expect(ids, hasLength(6));
      for (final t in [
        'product_ingredients',
        'product_prices',
        'product_concerns',
        'product_color_types',
        'product_traits',
      ]) {
        try {
          await db.delete(t, where: 'product_id IN (${ids.join(',')})');
        } on DatabaseException {
          // a table this schema does not have
        }
      }
      await db.delete('products', where: 'id IN (${ids.join(',')})');
      final before = (await db.query('products')).length;
      await db.setVersion(30);
      await a.close();

      final b = DatabaseHelper(path: path);
      addTearDown(b.close);
      final db2 = await b.database;
      expect(await db2.getVersion(), DatabaseHelper.dbVersion);
      final cols = (await db2.rawQuery(
        'PRAGMA table_info(users)',
      )).map((c) => c['name']);
      expect(cols, contains('hair_texture'));
      expect((await db2.query('products')).length, before + 6);
      final curl = (await db2.query(
        'products',
        where: 'name = ?',
        whereArgs: ['Curl Enhancing Conditioner'],
      )).single;
      expect(curl['category'], 'Волосы');
      expect(curl['inci_note'], isNotNull);
    },
  );
}
