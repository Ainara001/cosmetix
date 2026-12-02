import 'package:sqflite/sqflite.dart';

import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/models/recommendation.dart';

/// The person's feedback on products (SQLite v22, on the phone only).
class FeedbackRepository {
  const FeedbackRepository(this._helper);

  final DatabaseHelper _helper;

  static int? _b(bool? v) => v == null ? null : (v ? 1 : 0);
  static bool? _v(Object? v) => v == null ? null : v == 1;

  Future<Map<int, ProductFeedback>> all(int userId) async {
    final db = await _helper.database;
    final rows = await db.query(
      'product_feedback',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    return {
      for (final r in rows)
        r['product_id']! as int: ProductFeedback(
          productId: r['product_id']! as int,
          suited: _v(r['suited']),
          shadeLiked: _v(r['shade_liked']),
          wantSimilar: _v(r['want_similar']),
        ),
    };
  }

  Future<ProductFeedback?> of(int userId, int productId) async =>
      (await all(userId))[productId];

  /// Stores the feedback; all three answers empty removes the row.
  Future<void> save(int userId, ProductFeedback f) async {
    final db = await _helper.database;
    if (f.isEmpty) {
      await db.delete(
        'product_feedback',
        where: 'user_id = ? AND product_id = ?',
        whereArgs: [userId, f.productId],
      );
      return;
    }
    await db.insert('product_feedback', {
      'user_id': userId,
      'product_id': f.productId,
      'suited': _b(f.suited),
      'shade_liked': _b(f.shadeLiked),
      'want_similar': _b(f.wantSimilar),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Colour statuses the "close to a liked shade" boost trusts; the old
  /// `legacy_estimate` (from a packaging photo or picked by hand) is left out.
  static const trustedStatuses = [
    'manufacturer',
    'swatch_sampled',
    'measured_swatch',
  ];

  /// Shade colours with a trustworthy source, by product id.
  Future<Map<int, ShadeColour>> trustedShades() async {
    final db = await _helper.database;
    final rows = await db.query(
      'product_shades',
      columns: ['product_id', 'kind', 'colour'],
      where:
          'colour IS NOT NULL AND colour_status IN '
          '(${List.filled(trustedStatuses.length, '?').join(', ')})',
      whereArgs: trustedStatuses,
    );
    return {
      for (final r in rows)
        r['product_id']! as int: ShadeColour(
          r['kind']! as String,
          r['colour']! as int,
        ),
    };
  }
}
