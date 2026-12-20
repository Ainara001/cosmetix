import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/core/beauty/color_palettes.dart';
import 'package:cosmetix/core/colour/colour_science.dart';
import 'package:cosmetix/models/beauty_profile.dart';
import 'package:cosmetix/models/care_models.dart';
import 'package:cosmetix/models/reaction_insights.dart';
import 'package:cosmetix/repositories/care_repository.dart';
import 'package:cosmetix/repositories/feedback_repository.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/recommendation.dart';
import 'package:cosmetix/models/safety_models.dart';
import 'package:cosmetix/repositories/product_repository.dart';
import 'package:cosmetix/repositories/safety_repository.dart';
import 'package:cosmetix/repositories/user_repository.dart';
import 'package:cosmetix/services/age_safety.dart';
import 'package:cosmetix/services/catalog/product_classifier.dart';
import 'package:cosmetix/services/ingredient_analyzer.dart';
import 'package:cosmetix/services/ingredient_catalog.dart';

/// Everything needed to personalize the catalog for one user.
class PersonalizationContext {
  const PersonalizationContext({
    required this.profile,
    required this.blacklist,
    required this.candidates,
    this.history = const PersonalHistory.empty(),
  });

  const PersonalizationContext.empty()
    : profile = const BeautyProfile(),
      blacklist = const [],
      candidates = const [],
      history = const PersonalHistory.empty();

  final BeautyProfile profile;
  final List<BlacklistItem> blacklist;
  final List<ProductCandidate> candidates;

  /// Reactions and cosmetic bag, empty unless the user allowed using them.
  final PersonalHistory history;
}

/// Deterministic personalized ranking. No AI here: AI traits stored in SQLite
/// by the classifier are just more input, and the optional AI re-ranking
/// (see AiRecommendationRefiner) can only reorder what this service returns.
///
/// Pipeline: blacklist and age exclusion (hard) -> compatibility score -> sorting.
class RecommendationService {
  RecommendationService(
    this._products,
    this._safety,
    this._users, [
    this._care,
    this._feedback,
  ]);

  final ProductRepository _products;
  final SafetyRepository _safety;
  final UserRepository _users;
  final CareRepository? _care;
  final FeedbackRepository? _feedback;

  static const _classifier = ProductClassifier();

  Future<PersonalizationContext> loadContext(int userId) async {
    final user = await _users.getById(userId);
    final candidates = await _products.candidates(userId);
    // history is used only when the user agreed to it; the person's own
    // feedback is always used (they gave it to adapt the picks)
    final base = (user?.recoUseHistory ?? false)
        ? await _loadHistory(userId)
        : const PersonalHistory.empty();
    final feedback = await _feedback?.all(userId) ?? const {};
    final shades = feedback.isEmpty
        ? const <int, ShadeColour>{}
        : await _feedback!.trustedShades();
    return PersonalizationContext(
      profile: user?.beautyProfile ?? const BeautyProfile(),
      blacklist: await _safety.blacklist(userId),
      candidates: candidates,
      history: feedback.isEmpty
          ? base
          : PersonalHistory(
              reactedProducts: base.reactedProducts,
              ownedProductIds: base.ownedProductIds,
              sharedRiskIngredients: base.sharedRiskIngredients,
              feedback: feedback,
              liked: likedOf(candidates, feedback, shades),
              shades: shades,
            ),
    );
  }

  Future<PersonalHistory> _loadHistory(int userId) async {
    final reactions = await _safety.reactions(userId);
    final reacted = <int, int>{};
    for (final r in reactions) {
      if (r.severity > (reacted[r.productId] ?? 0)) {
        reacted[r.productId] = r.severity;
      }
    }
    final ingredients = <int, List<Ingredient>>{
      for (final id in reacted.keys) id: await _safety.ingredientsOf(id),
    };
    final shared = ReactionInsights.compute(reactions, ingredients);
    final bag = _care == null ? const <MyProduct>[] : await _care.bag(userId);
    return PersonalHistory(
      reactedProducts: reacted,
      ownedProductIds: {
        for (final p in bag)
          if (p.productId != null) p.productId!,
      },
      sharedRiskIngredients: {for (final i in shared.sharedIngredients) i.name},
    );
  }

  // ---- weights (sum of each product kind = 1) ----

  static const _colorWeights = (
    color: 0.35,
    undertone: 0.25,
    skin: 0.15,
    concern: 0.05,
    newness: 0.10,
    stock: 0.10,
  );
  static const _skincareWeights = (
    color: 0.0,
    undertone: 0.0,
    skin: 0.40,
    concern: 0.40,
    newness: 0.10,
    stock: 0.10,
  );

  /// True when an enabled blacklist item matches an ingredient of the product.
  static bool isBlacklisted(
    ProductCandidate c,
    List<BlacklistItem> blacklist,
  ) => IngredientAnalyzer.analyze(
    c.ingredients,
    blacklist,
  ).blacklistHits.isNotEmpty;

  /// Removes blacklisted products, scores the rest and sorts best-first.
  static List<Recommendation> rank({
    required Iterable<ProductCandidate> candidates,
    required BeautyProfile profile,
    required List<BlacklistItem> blacklist,
    PersonalHistory history = const PersonalHistory.empty(),
    DateTime? now,
  }) {
    final allowed = [
      for (final c in candidates)
        if (!isBlacklisted(c, blacklist) &&
            !AgeSafety.blocks(profile.age, IngredientCatalog.of(c.product)))
          c,
    ];
    final clock = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final result = [
      for (final c in allowed) _score(c, profile, clock, history),
    ];
    result.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return b.product.createdAt.compareTo(a.product.createdAt);
    });
    return result;
  }

  static Recommendation _score(
    ProductCandidate c,
    BeautyProfile profile,
    int nowMs,
    PersonalHistory history,
  ) {
    final reasons = <MatchReason>[];
    final w = c.isColorCosmetic ? _colorWeights : _skincareWeights;

    // color type / undertone: unknown or unspecified -> neutral 0.5
    var color = 0.5;
    var undertone = 0.5;
    final shade = c.isColorCosmetic ? c.product.shade : null;
    final byShade = shade == null
        ? null
        : _scoreShade(c, shade, profile, reasons);
    if (byShade != null) {
      // the shade's real colour was compared with the person (see below)
      (color, undertone) = byShade;
    } else {
      if (profile.colorType != null && c.colorTypes.isNotEmpty) {
        if (c.colorTypes.contains(profile.colorType)) {
          color = 1;
          reasons.add(
            MatchReason(MatchReasonType.colorType, profile.colorType!.label),
          );
        } else {
          color = 0;
        }
      }
      if (profile.undertone != null && c.undertones.isNotEmpty) {
        if (c.undertones.contains(profile.undertone)) {
          undertone = 1;
          reasons.add(
            MatchReason(MatchReasonType.undertone, profile.undertone!.label),
          );
        } else {
          undertone = 0;
        }
      }
    }

    // skin type
    var skin = 0.5;
    if (profile.skinType != null && c.skinTypes.isNotEmpty) {
      if (c.skinTypes.contains(profile.skinType)) {
        skin = 1;
        reasons.add(
          MatchReason(MatchReasonType.skinType, profile.skinType!.label),
        );
      } else {
        skin = 0.1;
      }
    }
    skin = _adjustForSensitivity(c, profile, skin, reasons);
    skin = _adjustForTags(c, profile, skin);

    // skin concerns: share of the user's concerns this product addresses
    var concern = 0.5;
    if (profile.concerns.isNotEmpty && c.concerns.isNotEmpty) {
      final hit = profile.concerns.where(c.concerns.contains).toList();
      concern = hit.length / profile.concerns.length;
      for (final h in hit) {
        reasons.add(MatchReason(MatchReasonType.concern, h.label));
      }
    }

    // newness: 1.0 for a product from today, ~0.5 after a month
    final ageDays = ((nowMs - c.product.createdAt) / 86400000).clamp(0, 3650);
    final newness = 1 / (1 + ageDays / 30);
    final stock = c.product.inStock ? 1.0 : 0.0;

    var total =
        w.color * color +
        w.undertone * undertone +
        w.skin * skin +
        w.concern * concern +
        w.newness * newness +
        w.stock * stock;
    total += _adjustForPreferences(c, profile, reasons);
    total += _adjustForHistory(c, history, reasons);
    total += _adjustForFeedback(c, history, reasons);
    total += _adjustForHair(c, profile, reasons);
    if (!reasons.any((r) => r.type == MatchReasonType.gentle)) {
      reasons.add(const MatchReason(MatchReasonType.noBlacklist));
    }
    return Recommendation(
      product: c.product,
      score: total.clamp(0.0, 1.0),
      reasons: reasons,
    );
  }

  /// Compares the real colour of a makeup shade with the person: the palette
  /// of their colour type (lips, cheeks, eyes) or, for a foundation or
  /// cushion, their skin tone. Returns (color, undertone) scores, or null when
  /// the profile has nothing to compare with, so the saved traits are used.
  static (double, double)? _scoreShade(
    ProductCandidate c,
    int shade,
    BeautyProfile profile,
    List<MatchReason> reasons,
  ) {
    if (c.product.isBaseMakeup) {
      final tone = profile.skinTone;
      if (tone == null) return null;
      final sim = ShadeMatcher.skinSimilarity(shade, tone, profile.undertone);
      reasons.add(
        MatchReason(
          sim >= 0.55
              ? MatchReasonType.skinShade
              : MatchReasonType.skinShadeOff,
          tone.label,
        ),
      );
      return (sim, sim);
    }
    final type = profile.colorType;
    if (type == null) return null;
    final sim = ShadeMatcher.similarity(shade, type);
    final nearest = ShadeMatcher.closestSeason(shade);
    final ownD = ShadeMatcher.paletteDistance(shade, type);
    final bestD = ShadeMatcher.paletteDistance(shade, nearest);
    final fits = nearest == type || (sim >= 0.5 && ownD <= bestD + 6);
    reasons.add(
      fits
          ? MatchReason(MatchReasonType.shadeFit, type.label)
          : MatchReason(MatchReasonType.shadeOff, nearest.label),
    );
    var undertone = 0.5;
    final want = profile.undertone;
    if (want != null) {
      final has = ShadeMatcher.undertoneOf(shade);
      undertone = want == Undertone.neutral ? 0.7 : (want == has ? 1.0 : 0.0);
      if (undertone == 1) {
        reasons.add(MatchReason(MatchReasonType.undertone, want.label));
      }
    }
    return (sim, undertone);
  }

  static bool _hasFragrance(ProductCandidate c) =>
      c.tags.contains('fragrance') ||
      c.ingredients.any(
        (i) => RegExp(
          r'parfum|fragrance|отдушк|парфюм',
          caseSensitive: false,
        ).hasMatch(i.name),
      );

  /// Preferences nudge the score by at most about +-0.1; they never hide a
  /// product.
  static double _adjustForPreferences(
    ProductCandidate c,
    BeautyProfile profile,
    List<MatchReason> reasons,
  ) {
    var adj = 0.0;
    if (profile.preferences.contains(Preferences.fragranceFree)) {
      if (c.tags.contains('fragrance_free') ||
          (!_hasFragrance(c) && c.ingredients.isNotEmpty)) {
        adj += 0.08;
        reasons.add(
          MatchReason(
            MatchReasonType.preference,
            Preferences.label(Preferences.fragranceFree),
          ),
        );
      } else if (_hasFragrance(c)) {
        adj -= 0.10;
      }
    }
    // "natural composition": the catalog has no checked measure of it (the old
    // natural_percent values came from the first mock-up, without a source),
    // so this preference does not move any product
    return adj;
  }

  /// Reactions noted by the user lower the score of that product (up to
  /// -0.32) and of products with the same cautionary ingredient (-0.08).
  /// This is a coincidence-based hint, not a proven cause.
  static double _adjustForHistory(
    ProductCandidate c,
    PersonalHistory history,
    List<MatchReason> reasons,
  ) {
    if (history.isEmpty) return 0;
    var adj = 0.0;
    final severity = history.reactedProducts[c.product.id];
    if (severity != null) {
      adj -= (0.12 + 0.04 * severity).clamp(0.0, 0.32);
      reasons.add(MatchReason(MatchReasonType.previousReaction, '$severity'));
    } else {
      for (final i in c.ingredients) {
        if (history.sharedRiskIngredients.contains(i.name)) {
          adj -= 0.08;
          reasons.add(MatchReason(MatchReasonType.sharedIngredient, i.name));
          break;
        }
      }
    }
    if (history.ownedProductIds.contains(c.product.id)) {
      reasons.add(const MatchReason(MatchReasonType.owned));
    }
    return adj;
  }

  /// The products the person liked, with what the "similar" boosts compare.
  static List<LikedProduct> likedOf(
    Iterable<ProductCandidate> candidates,
    Map<int, ProductFeedback> feedback, [
    Map<int, ShadeColour> shades = const {},
  ]) => [
    for (final c in candidates)
      if (feedback[c.product.id] case final f?)
        if (f.suited == true || f.shadeLiked == true || f.wantSimilar == true)
          LikedProduct(
            productId: c.product.id,
            title: '${c.product.brand} ${c.product.name}',
            form: _formOf(c.product),
            actives: _similarityActives(c.product),
            shade: shades[c.product.id],
            wantSimilar: f.wantSimilar ?? (f.suited == true),
            shadeLiked: f.shadeLiked == true,
          ),
  ];

  /// Classifier v2 form name, null when unknown.
  static String? _formOf(Product p) => _classifier
      .classify(name: p.name, category: p.category, inci: p.inci, zone: p.zone)
      .form
      ?.name;

  /// Groups present in almost every skincare product (glycerin is in most of
  /// the catalog's serums, toners and creams): sharing one says nothing about
  /// two products being alike, so the "similar" boost ignores them.
  static const _baseGroups = {'glycerin'};

  static Set<String> _similarityActives(Product p) =>
      IngredientCatalog.of(p).difference(_baseGroups);

  /// Shades closer than this (CIEDE2000) count as "close to a liked shade".
  static const likedShadeDeltaE = 10.0;

  /// The person's own feedback (engineering weights, docs/adaptive-profile.md):
  /// suited +0.10, not suited -0.30, shade disliked -0.15; a product of the
  /// same form sharing an active with a liked one +0.08; a shade close to a
  /// liked shade of the same kind +0.06 (trustworthy colours only). Each change
  /// is a reason the person can read.
  static double _adjustForFeedback(
    ProductCandidate c,
    PersonalHistory history,
    List<MatchReason> reasons,
  ) {
    if (history.feedback.isEmpty) return 0;
    var adj = 0.0;
    final own = history.feedback[c.product.id];
    if (own?.suited == true) {
      adj += 0.10;
      reasons.add(const MatchReason(MatchReasonType.feedbackSuited));
    } else if (own?.suited == false) {
      adj -= 0.30;
      reasons.add(const MatchReason(MatchReasonType.feedbackNotSuited));
    }
    if (own?.shadeLiked == false) {
      adj -= 0.15;
      reasons.add(const MatchReason(MatchReasonType.shadeDisliked));
    }
    if (own?.suited == false) return adj; // no "similar" boost for it
    final similar = history.liked.where(
      (l) => l.productId != c.product.id && l.wantSimilar,
    );
    if (similar.isNotEmpty) {
      final form = _formOf(c.product);
      final actives = _similarityActives(c.product);
      for (final l in similar) {
        if (form != null && form == l.form && actives.any(l.actives.contains)) {
          adj += 0.08;
          reasons.add(MatchReason(MatchReasonType.similarToLiked, l.title));
          break;
        }
      }
    }
    final shade = history.shades[c.product.id];
    if (shade != null) {
      for (final l in history.liked) {
        final ls = l.shade;
        if (l.productId == c.product.id ||
            !l.shadeLiked ||
            ls == null ||
            ls.kind != shade.kind) {
          continue;
        }
        if (ColourScience.deltaE2000(_lab(ls.colour), _lab(shade.colour)) <=
            likedShadeDeltaE) {
          adj += 0.06;
          reasons.add(MatchReason(MatchReasonType.closeToLikedShade, l.title));
          break;
        }
      }
    }
    return adj;
  }

  /// Hair products: a tag `hair_type:<code>` / `hair_texture:<code>` /
  /// `hair_concern:<code>` is set in the catalog only where the MAKER states
  /// the product for that hair (engineering weights: type +0.10, texture
  /// +0.12, each concern +0.06, at most two). The texture weighs a little more:
  /// a conditioner made for curls is the more specific statement.
  static double _adjustForHair(
    ProductCandidate c,
    BeautyProfile profile,
    List<MatchReason> reasons,
  ) {
    if (c.product.category != 'Волосы') return 0;
    var adj = 0.0;
    final t = profile.hairType;
    if (t != null && c.tags.contains('hair_type:${t.code}')) {
      adj += 0.10;
      reasons.add(MatchReason(MatchReasonType.hairType, t.label));
    }
    final x = profile.hairTexture;
    if (x != null && c.tags.contains('hair_texture:${x.code}')) {
      adj += 0.12;
      reasons.add(MatchReason(MatchReasonType.hairTexture, x.label));
    }
    var n = 0;
    for (final h in HairConcern.values) {
      if (!profile.hairConcerns.contains(h)) continue;
      if (!c.tags.contains('hair_concern:${h.code}')) continue;
      if (n++ >= 2) break;
      adj += 0.06;
      reasons.add(MatchReason(MatchReasonType.hairConcern, h.label));
    }
    return adj;
  }

  static Lab _lab(int argb) => ColourScience.fromRgb(
    (argb >> 16) & 0xFF,
    (argb >> 8) & 0xFF,
    argb & 0xFF,
  );

  static double _adjustForSensitivity(
    ProductCandidate c,
    BeautyProfile profile,
    double skin,
    List<MatchReason> reasons,
  ) {
    final sensitive =
        profile.skinType == SkinType.sensitive ||
        profile.concerns.contains(SkinConcern.sensitivity);
    if (!sensitive) return skin;
    final irritants = c.ingredients.where((i) => i.isAllergen || i.risk >= 2);
    if (irritants.isEmpty) {
      if (c.ingredients.isNotEmpty) {
        reasons.add(const MatchReason(MatchReasonType.gentle));
        return (skin + 0.15).clamp(0.0, 1.0);
      }
      return skin;
    }
    return (skin - 0.15 * irritants.length).clamp(0.0, 1.0);
  }

  static double _adjustForTags(
    ProductCandidate c,
    BeautyProfile profile,
    double skin,
  ) {
    var v = skin;
    final t = c.tags;
    if (profile.skinType == SkinType.dry && t.contains('hydrating')) {
      v += 0.15;
    }
    if (profile.skinType == SkinType.oily && t.contains('oil_control')) {
      v += 0.15;
    }
    if (profile.skinType == SkinType.sensitive &&
        (t.contains('soothing') || t.contains('fragrance_free'))) {
      v += 0.15;
    }
    if (profile.skinType == SkinType.sensitive && t.contains('fragrance')) {
      v -= 0.25;
    }
    return v.clamp(0.0, 1.0);
  }

  /// Convenience for the catalog: keeps only [products] (a filtered/searched
  /// subset) and returns them personalized.
  static List<Recommendation> rankProducts({
    required Iterable<Product> products,
    required PersonalizationContext context,
    DateTime? now,
  }) {
    final byId = {for (final p in products) p.id: p};
    final ranked = rank(
      candidates: context.candidates.where(
        (c) => byId.containsKey(c.product.id),
      ),
      profile: context.profile,
      blacklist: context.blacklist,
      history: context.history,
      now: now,
    );
    // use the caller's (fresh) product objects, e.g. the favourite flag
    return [
      for (final r in ranked)
        Recommendation(
          product: byId[r.product.id]!,
          score: r.score,
          reasons: r.reasons,
        ),
    ];
  }
}
