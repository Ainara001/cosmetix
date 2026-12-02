import 'package:flutter/foundation.dart';

import 'package:cosmetix/core/beauty/beauty_codes.dart';

import 'package:cosmetix/models/social_models.dart';
import 'package:cosmetix/repositories/review_repository.dart';

/// How the list of reviews is ordered.
enum ReviewSort { newest, worstFirst, bestFirst }

/// Reviews of one product (created by the reviews screen).
class ReviewsProvider extends ChangeNotifier {
  ReviewsProvider(this._repo, this.productId);

  final ReviewRepository _repo;
  final int productId;

  List<Review> reviews = [];
  bool loading = true;

  /// Reviews of people (the bundled examples are not counted).
  List<Review> get real => [for (final r in reviews) if (!r.isDemo) r];

  /// The average of the reviews of people only; 0 when there is none.
  double get average {
    final r = real;
    return r.isEmpty ? 0 : r.fold<int>(0, (s, x) => s + x.rating) / r.length;
  }

  ReviewSort sort = ReviewSort.newest;

  /// When set, only reviews of authors with this skin type / undertone.
  SkinType? skinType;
  Undertone? undertone;

  void setSort(ReviewSort v) {
    sort = v;
    notifyListeners();
  }

  void setFilter({SkinType? skin, Undertone? tone}) {
    skinType = skin;
    undertone = tone;
    notifyListeners();
  }

  /// The reviews to show: filtered by the author's skin type and undertone,
  /// then ordered (ties: newest first).
  List<Review> get visible {
    final out = [
      for (final r in reviews)
        if ((skinType == null || r.skinType == skinType) &&
            (undertone == null || r.undertone == undertone))
          r,
    ];
    int byDate(Review a, Review b) => b.createdAt.compareTo(a.createdAt);
    out.sort(switch (sort) {
      ReviewSort.newest => byDate,
      ReviewSort.worstFirst => (a, b) {
        final c = a.rating.compareTo(b.rating);
        return c != 0 ? c : byDate(a, b);
      },
      ReviewSort.bestFirst => (a, b) {
        final c = b.rating.compareTo(a.rating);
        return c != 0 ? c : byDate(a, b);
      },
    });
    return out;
  }

  Future<void> load() async {
    try {
      reviews = await _repo.forProduct(productId);
    } catch (e) {
      debugPrint('reviews load failed: $e');
    }
    loading = false;
    notifyListeners();
  }

  Future<void> add({
    required int userId,
    required String author,
    required int rating,
    required String body,
    String? photoPath,
    SkinType? skinType,
    Undertone? undertone,
  }) async {
    await _repo.add(
      productId: productId,
      userId: userId,
      author: author,
      rating: rating,
      body: body,
      photoPath: photoPath,
      skinType: skinType,
      undertone: undertone,
    );
    await load();
  }

  Future<String> savePhoto(String path) => _repo.savePhoto(path);

  Future<void> edit(
    Review review,
    int rating,
    String body, {
    String? photoPath,
  }) async {
    await _repo.update(review.id, rating, body, photoPath: photoPath);
    await load();
  }

  Future<void> delete(Review review) async {
    await _repo.delete(review.id);
    await load();
  }
}
