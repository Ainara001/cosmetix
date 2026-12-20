import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/safety_models.dart';

/// A product together with everything the recommendation logic needs.
class ProductCandidate {
  const ProductCandidate({
    required this.product,
    this.skinTypes = const {},
    this.colorTypes = const {},
    this.undertones = const {},
    this.concerns = const {},
    this.tags = const {},
    this.ingredients = const [],
  });

  final Product product;
  final Set<SkinType> skinTypes;
  final Set<ColorType> colorTypes;
  final Set<Undertone> undertones;
  final Set<SkinConcern> concerns;
  final Set<String> tags;
  final List<Ingredient> ingredients;

  /// Decorative cosmetics (lips, eyes, face makeup): color type matters most.
  bool get isColorCosmetic => product.category == 'Макияж';
}

/// Why a product fits (shown on the product page).
enum MatchReasonType {
  colorType,
  undertone,
  skinType,
  concern,
  gentle,
  noBlacklist,

  /// Matches a personal preference (no fragrance, natural composition).
  preference,

  /// The user noted a reaction to this very product (history, with consent).
  previousReaction,

  /// Shares a cautionary ingredient with products that caused reactions.
  sharedIngredient,

  /// The user already has this product in the cosmetic bag.
  owned,

  /// The product's shade is close to the palette of the user's colour type
  /// (detail: the colour type).
  shadeFit,

  /// The shade is closer to another colour type (detail: that type).
  shadeOff,

  /// A foundation shade is close to the user's skin tone (detail: the tone).
  skinShade,

  /// A foundation shade differs from the user's skin tone (detail: the tone).
  skinShadeOff,

  /// The person said this product suited them.
  feedbackSuited,

  /// The person said this product did not suit them.
  feedbackNotSuited,

  /// The person did not like this shade.
  shadeDisliked,

  /// Same kind of product with an active of one the person liked (detail:
  /// that product).
  similarToLiked,

  /// A shade close to one the person liked (detail: that product).
  closeToLikedShade,

  /// A hair product the maker states for the person's hair type (detail: the
  /// hair type).
  hairType,

  /// A hair product the maker states for one of the person's hair concerns
  /// (detail: the concern).
  hairConcern,

  /// A hair product the maker states for the person's hair texture: straight,
  /// wavy or curly (detail: the texture).
  hairTexture,
}

/// The person's own answers about a product (each may be unanswered).
class ProductFeedback {
  const ProductFeedback({
    required this.productId,
    this.suited,
    this.shadeLiked,
    this.wantSimilar,
  });

  final int productId;
  final bool? suited;
  final bool? shadeLiked;
  final bool? wantSimilar;

  bool get isEmpty =>
      suited == null && shadeLiked == null && wantSimilar == null;

  ProductFeedback copyWith({
    Object? suited = _keep,
    Object? shadeLiked = _keep,
    Object? wantSimilar = _keep,
  }) => ProductFeedback(
    productId: productId,
    suited: suited == _keep ? this.suited : suited as bool?,
    shadeLiked: shadeLiked == _keep ? this.shadeLiked : shadeLiked as bool?,
    wantSimilar: wantSimilar == _keep ? this.wantSimilar : wantSimilar as bool?,
  );

  static const _keep = Object();
}

/// A product the person liked, as the scoring needs it: to find similar
/// products (same form, shared actives) and close shades.
class LikedProduct {
  const LikedProduct({
    required this.productId,
    required this.title,
    required this.form,
    required this.actives,
    required this.shade,
    required this.wantSimilar,
    required this.shadeLiked,
  });

  final int productId;
  final String title;

  /// Classifier v2 form name (null when unknown).
  final String? form;
  final Set<String> actives;

  /// The shade colour with a trustworthy source, null otherwise.
  final ShadeColour? shade;

  /// The person wants similar products (null: not said, treated as yes when
  /// the product suited them).
  final bool wantSimilar;
  final bool shadeLiked;
}

/// A shade colour the "close to a liked shade" boost may compare: only from
/// the manufacturer, an official swatch or a measurement (not the old catalog
/// estimate taken from a packaging photo).
class ShadeColour {
  const ShadeColour(this.kind, this.colour);

  /// `product_shades.kind` (lips, eyeshadow, blush): only shades of one kind
  /// are compared.
  final String kind;

  /// ARGB.
  final int colour;
}

/// What the user's own history says (only when they allowed it).
class PersonalHistory {
  const PersonalHistory({
    this.reactedProducts = const {},
    this.ownedProductIds = const {},
    this.sharedRiskIngredients = const {},
    this.feedback = const {},
    this.liked = const [],
    this.shades = const {},
  });

  const PersonalHistory.empty() : this();

  /// product id -> highest severity (1..5) noted in the diary.
  final Map<int, int> reactedProducts;

  /// Catalog products in the cosmetic bag.
  final Set<int> ownedProductIds;

  /// Cautionary ingredients found in several products with reactions.
  final Set<String> sharedRiskIngredients;

  /// The person's own feedback, by product id. Used without the history
  /// consent: it is what the person told the app to adapt the picks.
  final Map<int, ProductFeedback> feedback;

  /// Products the person liked (suited or liked shade), for "similar" boosts.
  final List<LikedProduct> liked;

  /// Shade colours with a trustworthy source, by product id.
  final Map<int, ShadeColour> shades;

  bool get isEmpty =>
      reactedProducts.isEmpty &&
      ownedProductIds.isEmpty &&
      sharedRiskIngredients.isEmpty &&
      feedback.isEmpty;
}

class MatchReason {
  const MatchReason(this.type, [this.detail]);

  final MatchReasonType type;

  /// Localizable label of the matched profile value (e.g. «Тёплый»).
  final String? detail;
}

class Recommendation {
  const Recommendation({
    required this.product,
    required this.score,
    required this.reasons,
  });

  final Product product;

  /// 0..1
  final double score;
  final List<MatchReason> reasons;

  int get matchPercent => (score * 100).round().clamp(0, 100);
}
