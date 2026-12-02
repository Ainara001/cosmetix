import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_theme.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/models/recommendation.dart';
import 'package:cosmetix/providers/auth_provider.dart';
import 'package:cosmetix/repositories/feedback_repository.dart';
import 'package:cosmetix/repositories/product_repository.dart';
import 'package:cosmetix/repositories/safety_repository.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/services/recommendation_service.dart';
import 'package:cosmetix/widgets/product_feedback_card.dart';

/// Adaptive Beauty Profile: the person's feedback changes the next picks,
/// with a reason each time; it stays on the phone.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  currentLang = AppLang.ru;

  late DatabaseHelper h;
  late FeedbackRepository fb;
  late RecommendationService reco;
  setUp(() async {
    h = DatabaseHelper(path: inMemoryDatabasePath);
    await h.database;
    fb = FeedbackRepository(h);
    reco = RecommendationService(
      ProductRepository(h),
      SafetyRepository(h),
      UserRepository(h),
      null,
      fb,
    );
  });
  tearDown(() => h.close());

  Future<int> idOf(String name) async =>
      ((await (await h.database).query(
            'products',
            columns: ['id'],
            where: 'name = ?',
            whereArgs: [name],
          )).single['id']!
          as int);

  final now = DateTime(2026, 12, 2);

  Future<Recommendation?> recOf(int id) async {
    final ctx = await reco.loadContext(1);
    final all = RecommendationService.rank(
      candidates: ctx.candidates,
      profile: ctx.profile,
      blacklist: ctx.blacklist,
      history: ctx.history,
      now: now, // fixed: the newness part of the score depends on the time
    );
    return all.where((r) => r.product.id == id).firstOrNull;
  }

  test(
    '"did not suit" lowers the product and says why; taking it back restores it',
    () async {
      final id = await idOf('Glow Serum: Propolis + Niacinamide');
      final before = (await recOf(id))!.score;
      await fb.save(1, ProductFeedback(productId: id, suited: false));
      final after = (await recOf(id))!;
      expect(after.score, lessThan(before));
      expect(
        after.reasons.map((r) => r.type),
        contains(MatchReasonType.feedbackNotSuited),
      );
      await fb.save(1, ProductFeedback(productId: id)); // all answers empty
      expect((await recOf(id))!.score, closeTo(before, 1e-9));
      expect(await fb.of(1, id), isNull);
    },
  );

  test(
    'a liked serum lifts another serum with a shared active, unless "no similar"',
    () async {
      final liked = await idOf('Glow Serum: Propolis + Niacinamide');
      // both classified as serums, sharing hyaluronic acid and centella
      final other = await idOf('Dive-In Serum');
      // a toner with centella: shared active, another form, no boost
      final toner = await idOf('Heartleaf 77% Soothing Toner');
      final base = (await recOf(other))!;
      await fb.save(1, ProductFeedback(productId: liked, suited: true));
      final up = (await recOf(other))!;
      expect(
        up.reasons.map((r) => r.type),
        contains(MatchReasonType.similarToLiked),
      );
      expect(up.score, greaterThanOrEqualTo(base.score));
      expect(
        (await recOf(toner))?.reasons.map((r) => r.type) ?? const [],
        isNot(contains(MatchReasonType.similarToLiked)),
      );
      await fb.save(
        1,
        ProductFeedback(productId: liked, suited: true, wantSimilar: false),
      );
      final off = (await recOf(other))!;
      expect(
        off.reasons.map((r) => r.type),
        isNot(contains(MatchReasonType.similarToLiked)),
      );
    },
  );

  test(
    'a liked shade lifts a close shade of the same kind, only with trustworthy colours',
    () async {
      final lip = await idOf('Heart Jam Glow Lip');
      final tint = await idOf('Ink Mood Glowy Tint 03 Rose In Mind');
      final eyes = await idOf('Better Than Eyes');
      await fb.save(1, ProductFeedback(productId: lip, shadeLiked: true));
      // the catalog colours are estimates from packaging photos: no boost
      expect(
        (await recOf(tint))!.reasons.map((r) => r.type),
        isNot(contains(MatchReasonType.closeToLikedShade)),
      );
      // test colours marked as given by the manufacturer
      final db = await h.database;
      for (final (id, colour) in [
        (lip, 0xFFC0605A),
        (tint, 0xFFC4645E),
        (eyes, 0xFFC0605A),
      ]) {
        expect(
          await db.update(
            'product_shades',
            {
              'colour': colour,
              'colour_status': 'manufacturer',
              'colour_source': 'test',
            },
            where: 'product_id = ?',
            whereArgs: [id],
          ),
          1,
        );
      }
      expect(
        (await recOf(tint))!.reasons.map((r) => r.type),
        contains(MatchReasonType.closeToLikedShade),
      );
      // same colour, but eyeshadow: not compared with a lip shade
      expect(
        (await recOf(eyes))!.reasons.map((r) => r.type),
        isNot(contains(MatchReasonType.closeToLikedShade)),
      );
      final before = (await recOf(tint))!.score;
      await fb.save(1, ProductFeedback(productId: tint, shadeLiked: false));
      final after = (await recOf(tint))!;
      expect(after.score, lessThan(before));
      expect(
        after.reasons.map((r) => r.type),
        contains(MatchReasonType.shadeDisliked),
      );
    },
  );

  test('a v21 database is upgraded to v22 and keeps the user data', () async {
    final dir = await Directory.systemTemp.createTemp('cx_v22');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/c.db';
    final a = DatabaseHelper(path: path);
    final db = await a.database;
    final users = (await db.query('users')).length;
    await db.execute('DROP TABLE product_feedback');
    await db.execute('PRAGMA user_version = 21');
    await a.close();
    final b = DatabaseHelper(path: path);
    final db2 = await b.database;
    expect((await db2.query('users')).length, users);
    await FeedbackRepository(
      b,
    ).save(1, const ProductFeedback(productId: 1, suited: true));
    expect((await FeedbackRepository(b).of(1, 1))!.suited, isTrue);
    await b.close();
  });

  testWidgets('the card stores an answer and a second tap takes it back', (
    t,
  ) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final users = UserRepository(h);
    await t.runAsync(() => users.setCurrentUser(1));
    final auth = AuthProvider(users);
    await t.runAsync(auth.restoreSession);
    final product = (await t.runAsync(
      () => ProductRepository(h).getAll(1),
    ))!.first;
    await t.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DatabaseHelper>.value(value: h),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: ProductFeedbackCard(product: product)),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await t.pump();
    }
    await t.tap(find.byKey(const Key('feedback-suited-no')));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await t.pump();
    expect((await t.runAsync(() => fb.of(1, product.id)))!.suited, isFalse);
    await t.tap(find.byKey(const Key('feedback-suited-no')));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await t.pump();
    expect(await t.runAsync(() => fb.of(1, product.id)), isNull);
  });
}
