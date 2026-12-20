import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/recommendation.dart';
import 'package:cosmetix/services/catalog/product_classifier.dart';
import 'package:cosmetix/services/routine_checks.dart';

/// One step of a care routine. Face: cleanse -> tone -> treat -> moisturize ->
/// protect. Hair: shampoo -> conditioner -> leave-in care.
enum CareStep {
  cleanse('Очищение'),
  tone('Тонер или эссенция'),
  treat('Сыворотка'),
  moisturize('Крем'),
  protect('Защита от солнца'),
  shampoo('Шампунь'),
  condition('Бальзам-кондиционер'),
  hairCare('Несмываемый уход для волос');

  const CareStep(this.label);

  /// Russian source label (translated with `tr`).
  final String label;

  bool get isHair => this == shampoo || this == condition || this == hairCare;
}

/// A product of another step that completes the care of the open product.
class ComplementPick {
  const ComplementPick(this.step, this.recommendation);

  final CareStep step;

  /// The product with the app's own score and reasons for this person.
  final Recommendation recommendation;

  Product get product => recommendation.product;
}

/// "Goes with your care": for a product of one step, the best product of each
/// neighbouring step. No AI and no "bought together" statistics: the step is
/// read from the name, the category and the INCI list, the order comes from
/// the person's own ranking (blacklist and age rules already applied), and a
/// product that conflicts with the open one (active rules) is never offered.
class RoutineComplement {
  RoutineComplement._();

  static const _classifier = ProductClassifier();

  /// Which steps complete a product of a step, most useful first.
  static const _next = {
    CareStep.cleanse: [CareStep.tone, CareStep.treat, CareStep.moisturize],
    CareStep.tone: [CareStep.treat, CareStep.moisturize, CareStep.cleanse],
    CareStep.treat: [CareStep.moisturize, CareStep.tone, CareStep.cleanse],
    CareStep.moisturize: [CareStep.cleanse, CareStep.treat, CareStep.protect],
    CareStep.protect: [CareStep.cleanse, CareStep.moisturize],
    CareStep.shampoo: [CareStep.condition, CareStep.hairCare],
    CareStep.condition: [CareStep.shampoo, CareStep.hairCare],
    CareStep.hairCare: [CareStep.shampoo, CareStep.condition],
  };

  /// The routine step of [p], or null for makeup, perfume, body care, masks
  /// and anything the name and the INCI list do not tell.
  static CareStep? stepOf(Product p) {
    final form = _classifier
        .classify(
          name: p.name,
          category: p.category,
          inci: p.inci,
          zone: p.zone,
        )
        .form;
    if (p.category == 'Волосы') {
      return switch (form) {
        ProductForm.shampoo => CareStep.shampoo,
        ProductForm.conditioner => CareStep.condition,
        // a curl cream or hair oil: neither washed nor rinsed off
        ProductForm.hairCare => CareStep.hairCare,
        // a hair mask or a name that does not tell: no routine step
        _ => null,
      };
    }
    if (p.category != 'Уход за лицом') return null;
    return switch (form) {
      ProductForm.cleanser ||
      ProductForm.micellar ||
      ProductForm.cleansingOil => CareStep.cleanse,
      ProductForm.toner || ProductForm.essence => CareStep.tone,
      ProductForm.serum ||
      ProductForm.ampoule ||
      ProductForm.peeling => CareStep.treat,
      ProductForm.cream ||
      ProductForm.gel ||
      ProductForm.lotion => CareStep.moisturize,
      ProductForm.sunscreen => CareStep.protect,
      _ => null,
    };
  }

  /// Up to [limit] picks for [product], one per neighbouring step. [ranked] is
  /// the person's ranking, best first (`CatalogProvider.recommend`).
  static List<ComplementPick> forProduct(
    Product product,
    List<Recommendation> ranked, {
    int limit = 3,
  }) {
    final step = stepOf(product);
    if (step == null) return const [];
    final me = RoutineItem.fromProduct(product);
    final picks = <ComplementPick>[];
    for (final want in _next[step]!) {
      for (final r in ranked) {
        final p = r.product;
        if (p.id == product.id || stepOf(p) != want) continue;
        // never offer a product that clashes with the open one
        if (ActiveRules.check([me, RoutineItem.fromProduct(p)]).isNotEmpty) {
          continue;
        }
        picks.add(ComplementPick(want, r));
        break;
      }
      if (picks.length >= limit) break;
    }
    return picks;
  }

  /// The morning, evening and hair routines of the quick test.
  static const morning = [
    CareStep.cleanse,
    CareStep.tone,
    CareStep.moisturize,
    CareStep.protect,
  ];
  static const evening = [
    CareStep.cleanse,
    CareStep.tone,
    CareStep.treat,
    CareStep.moisturize,
  ];
  static const hair = [CareStep.shampoo, CareStep.condition];

  /// One product per step of [steps], the best of the person's ranking whose
  /// actives do not clash with the products already chosen for this routine.
  /// A step with no such product is left out (never filled with a guess).
  static List<ComplementPick> routine(
    List<CareStep> steps,
    List<Recommendation> ranked,
  ) {
    final chosen = <ComplementPick>[];
    for (final step in steps) {
      for (final r in ranked) {
        if (stepOf(r.product) != step) continue;
        if (chosen.any((c) => c.product.id == r.product.id)) continue;
        final items = [
          for (final c in chosen) RoutineItem.fromProduct(c.product),
          RoutineItem.fromProduct(r.product),
        ];
        if (ActiveRules.check(items).isNotEmpty) continue;
        chosen.add(ComplementPick(step, r));
        break;
      }
    }
    return chosen;
  }
}
