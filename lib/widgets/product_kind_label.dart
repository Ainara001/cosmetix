import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/product_filter.dart';
import 'package:cosmetix/services/catalog/product_classifier.dart';
import 'package:cosmetix/widgets/product_kind_card.dart';

/// A short word for what a product is ("Палетка", "Тинт", "Сыворотка"), for
/// the product tile. Makeup is told by its name (the classifier only knows
/// "makeup"), the rest by the classifier; null when neither says.
abstract final class ProductKindLabel {
  // the classifier result per product (the label is translated on output)
  static final _forms = <String, ProductForm?>{};

  static const _makeup = <(String, String)>[
    ('palette', 'Палетка'),
    ('mascara', 'Тушь'),
    ('cushion', 'Кушон'),
    ('tint', 'Тинт'),
    ('gloss', 'Блеск для губ'),
    ('blush', 'Румяна'),
    ('cheek', 'Румяна'),
    ('lip mask', 'Маска для губ'),
    ('sleeping mask', 'Маска для губ'),
  ];

  static String? of(Product p) {
    final name = p.name.toLowerCase();
    if (p.category == 'Макияж') {
      for (final (word, label) in _makeup) {
        if (name.contains(word)) return tr(label);
      }
      return switch (p.zone) {
        'Губы' => tr('Для губ'),
        'Глаза' => tr('Для глаз'),
        'Лицо' => tr('Для лица'),
        _ => null,
      };
    }
    final key = '${p.brand}|${p.name}|${p.inci.length}';
    final form = _forms.containsKey(key)
        ? _forms[key]
        : _forms[key] = ProductFilter.formOf(p);
    if (form == null || form == ProductForm.makeup) return null;
    return ProductKindCard.formLabel(form);
  }
}
