import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/recommendation.dart';
import 'package:cosmetix/services/catalog/product_classifier.dart';
import 'package:cosmetix/services/ingredient_catalog.dart';

/// One product of a comparison with what the app knows about it.
class ComparedProduct {
  const ComparedProduct({
    required this.product,
    required this.kind,
    required this.actives,
    required this.fit,
    required this.blacklisted,
  });

  final Product product;

  /// Classifier v2: form, rinse-off, purposes (from the name, category, INCI).
  final ProductClass kind;

  /// Active ingredient groups found in the INCI list.
  final Set<String> actives;

  /// The app's match with the person's profile, null without a profile or
  /// when the product is excluded.
  final Recommendation? fit;
  final bool blacklisted;

  String get title => '${product.brand} ${product.name}';
}

/// A difference in words: a Russian source template and its values (the
/// screen translates it with `trf`). A value that is a list holds active group
/// codes: the screen turns them into translated labels.
class ComparisonNote {
  const ComparisonNote(this.template, [this.values = const {}]);

  final String template;
  final Map<String, Object> values;
}

class ComparisonResult {
  const ComparisonResult({
    required this.items,
    required this.commonActives,
    required this.notes,
  });

  final List<ComparedProduct> items;

  /// Active groups every compared product has.
  final Set<String> commonActives;

  /// The differences, most useful first.
  final List<ComparisonNote> notes;

  /// Actives only this product has (among the compared ones).
  Set<String> uniqueActives(ComparedProduct p) => {
    for (final a in p.actives)
      if (items.where((o) => o.actives.contains(a)).length == 1) a,
  };
}

/// Smart Product Comparison: two or three products side by side, by what
/// the app computed: form and purpose (classifier v2), the active groups of
/// the INCI list, the verified price, the blacklist and the profile match.
/// No language model; a price is compared only when both are verified.
abstract final class ProductComparison {
  static const maxItems = 3;
  static const _classifier = ProductClassifier();

  static ComparisonResult compare(
    List<Product> products, {
    Recommendation? Function(int productId)? fitOf,
    bool Function(int productId)? blacklisted,
  }) {
    final items = [
      for (final p in products.take(maxItems))
        ComparedProduct(
          product: p,
          kind: _classifier.classify(
            name: p.name,
            category: p.category,
            inci: p.inci,
            zone: p.zone,
          ),
          actives: IngredientCatalog.of(p),
          fit: fitOf?.call(p.id),
          blacklisted: blacklisted?.call(p.id) ?? false,
        ),
    ];
    final common = items.isEmpty
        ? <String>{}
        : items.map((i) => i.actives).reduce((a, b) => a.intersection(b));
    final result = ComparisonResult(
      items: items,
      commonActives: common,
      notes: const [],
    );
    return ComparisonResult(
      items: items,
      commonActives: common,
      notes: _notes(result),
    );
  }

  static List<ComparisonNote> _notes(ComparisonResult r) {
    final notes = <ComparisonNote>[];
    final items = r.items;
    if (items.length < 2) return notes;

    // safety first: a blacklisted ingredient
    for (final i in items.where((i) => i.blacklisted)) {
      notes.add(
        ComparisonNote('В {p} есть компонент из вашего чёрного списка.', {
          'p': i.title,
        }),
      );
    }

    // what the products ARE
    final forms = {for (final i in items) i.kind.form};
    if (forms.length > 1 && !forms.contains(null)) {
      notes.add(
        const ComparisonNote(
          'Это разные виды средств: сравнивайте их как разные шаги ухода.',
        ),
      );
    }
    final rinse = {for (final i in items) i.kind.rinseOff};
    if (rinse.contains(true) && rinse.contains(false)) {
      for (final i in items.where((i) => i.kind.rinseOff == true)) {
        notes.add(
          ComparisonNote('{p} смывается: активы работают недолго.', {
            'p': i.title,
          }),
        );
      }
    }

    // composition
    for (final i in items) {
      final only = r.uniqueActives(i);
      if (only.isNotEmpty) {
        notes.add(
          ComparisonNote('Только в {p}: {actives}.', {
            'p': i.title,
            'actives': only.toList()..sort(),
          }),
        );
      }
    }
    if (r.commonActives.isNotEmpty) {
      notes.add(
        ComparisonNote('Общее у всех: {actives}.', {
          'actives': r.commonActives.toList()..sort(),
        }),
      );
    }

    // price: only verified prices are compared
    final unpriced = items.where((i) => !i.product.hasPrice).toList();
    if (unpriced.isNotEmpty) {
      notes.add(
        ComparisonNote('Цена не подтверждена: {p}. Сравнить цены нельзя.', {
          'p': unpriced.map((i) => i.title).join(', '),
        }),
      );
    } else {
      final byPrice = [...items]
        ..sort((a, b) => a.product.price.compareTo(b.product.price));
      final diff = byPrice.last.product.price - byPrice.first.product.price;
      if (diff > 0) {
        notes.add(
          ComparisonNote('{p} дешевле всех: на {d} ₸ меньше самого дорогого.', {
            'p': byPrice.first.title,
            'd': diff,
          }),
        );
      }
    }

    // the person's profile
    final fitted = items.where((i) => i.fit != null).toList();
    if (fitted.length >= 2) {
      fitted.sort((a, b) => b.fit!.matchPercent.compareTo(a.fit!.matchPercent));
      if (fitted.first.fit!.matchPercent > fitted.last.fit!.matchPercent) {
        notes.add(
          ComparisonNote(
            'По вашему профилю приложение ставит выше {p} ({a}% против {b}%).',
            {
              'p': fitted.first.title,
              'a': fitted.first.fit!.matchPercent,
              'b': fitted.last.fit!.matchPercent,
            },
          ),
        );
      }
    }
    return notes;
  }
}
