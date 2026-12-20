import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/models/recommendation.dart';
import 'package:cosmetix/repositories/product_repository.dart';
import 'package:cosmetix/repositories/safety_repository.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/services/recommendation_service.dart';

/// Hair: the type and concerns in the profile, and hair products lifted only
/// where their maker states them for that hair (tags from the maker's page).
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
      now: DateTime(2026, 12, 3),
    );
  }

  test('hair type and concerns are saved and read as a profile', () async {
    final users = UserRepository(h);
    await users.updateBeauty(
      1,
      hairType: HairType.dry.label,
      hairConcerns: [HairConcern.frizz.label, HairConcern.colored.label],
    );
    final u = (await users.getById(1))!;
    expect(u.beautyProfile.hairType, HairType.dry);
    expect(u.beautyProfile.hairConcerns, {
      HairConcern.frizz,
      HairConcern.colored,
    });
  });

  test(
    'the maker states the oil for all hair and frizz: reasons say so',
    () async {
      await UserRepository(h).updateBeauty(
        1,
        hairType: HairType.dry.label,
        hairConcerns: [HairConcern.frizz.label],
      );
      final all = await rankFor(1);
      final oil = all.singleWhere(
        (r) => r.product.name == 'Moroccanoil Treatment Original',
      );
      final types = oil.reasons.map((r) => r.type);
      expect(types, contains(MatchReasonType.hairType));
      expect(types, contains(MatchReasonType.hairConcern));
      // a product without such a statement from its maker gets no hair reason
      // Kérastase states frizz (not a hair type): the concern only
      final chroma = all.singleWhere(
        (r) =>
            r.product.name == 'Chroma Absolu Bain Riche Chroma Respect Shampoo',
      );
      final chromaTypes = chroma.reasons.map((r) => r.type);
      expect(chromaTypes, contains(MatchReasonType.hairConcern));
      expect(chromaTypes, isNot(contains(MatchReasonType.hairType)));
      // the products of DB v31-32 whose makers state dry hair or frizz
      for (final name in [
        'Hydrating Conditioner',
        'Frizz Control Conditioner',
        'Hydrating Shampoo',
        'Curl Manifesto Crème De Jour Fondamentale Hair Cream',
      ]) {
        expect(
          all
              .singleWhere((r) => r.product.name == name)
              .reasons
              .map((m) => m.type),
          anyOf(
            contains(MatchReasonType.hairType),
            contains(MatchReasonType.hairConcern),
          ),
          reason: name,
        );
      }
      const stated = {
        'Moroccanoil Treatment Original',
        'Chroma Absolu Bain Riche Chroma Respect Shampoo',
        'Hydrating Conditioner',
        'Frizz Control Conditioner',
        'Hydrating Shampoo',
        'Curl Manifesto Crème De Jour Fondamentale Hair Cream',
      };
      for (final r in all) {
        if (stated.contains(r.product.name)) continue;
        expect(
          r.reasons.map((m) => m.type),
          isNot(
            anyOf(
              contains(MatchReasonType.hairType),
              contains(MatchReasonType.hairConcern),
            ),
          ),
          reason: r.product.name,
        );
      }
    },
  );

  test(
    'without hair in the profile nothing changes for hair products',
    () async {
      final all = await rankFor(1);
      final oil = all.singleWhere(
        (r) => r.product.name == 'Moroccanoil Treatment Original',
      );
      expect(
        oil.reasons.map((r) => r.type),
        isNot(contains(MatchReasonType.hairType)),
      );
    },
  );

  test('a v25 database gets the hair columns and the new product', () async {
    final dir = await Directory.systemTemp.createTemp('cx_v26');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    await db.delete(
      'products',
      where: 'name = ?',
      whereArgs: ['Moroccanoil Treatment Original'],
    );
    await db.setVersion(25);
    await a.close();
    final b = DatabaseHelper(path: path);
    final db2 = await b.database;
    expect(await db2.getVersion(), DatabaseHelper.dbVersion);
    expect(
      await db2.query(
        'products',
        where: 'name = ?',
        whereArgs: ['Moroccanoil Treatment Original'],
      ),
      hasLength(1),
    );
    final u = (await db2.query('users', limit: 1)).single;
    expect(u.containsKey('hair_type'), isTrue);
    await b.close();
  });
}
