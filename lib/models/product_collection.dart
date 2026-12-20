import 'package:flutter/material.dart';

import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/product_filter.dart';

/// A ready-made shelf on the home screen ("Подборки по составу").
///
/// A collection is only a preset of the catalog's own composition filter: it
/// is matched against the published INCI text, the same way as "Фильтры",
/// so every product in it can be checked on its card. It promises nothing
/// about the result on the skin. Collections are built from what the catalog
/// can prove: there is no "Korean makeup" shelf, because the country of a
/// product is not confirmed by a source yet.
class ProductCollection {
  const ProductCollection({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.filter,
  });

  /// Stable id (widget keys, tests).
  final String key;

  /// Russian source texts (translated with `tr`).
  final String title;
  final String subtitle;
  final IconData icon;

  /// What the catalog opens with; the person can change it there.
  final ProductFilter filter;

  /// A shelf with fewer products than this is not shown on the home screen.
  static const minProducts = 3;

  static const _care = 'Уход за лицом';
  static const _face = 'Лицо';

  static const all = [
    ProductCollection(
      key: 'calm',
      title: 'Успокаивающий уход',
      subtitle: 'Центелла, пантенол, аллантоин, бета-глюкан',
      icon: Icons.eco_outlined,
      filter: ProductFilter(
        category: _care,
        zone: _face,
        withIngredients: {'centella', 'panthenol', 'allantoin', 'beta_glucan'},
        anyIngredient: true,
      ),
    ),
    ProductCollection(
      key: 'moisture',
      title: 'Увлажнение',
      subtitle: 'Гиалуроновая кислота, церамиды, сквалан',
      icon: Icons.water_drop_outlined,
      filter: ProductFilter(
        category: _care,
        zone: _face,
        withIngredients: {'hyaluronic', 'ceramide', 'squalane'},
        anyIngredient: true,
      ),
    ),
    ProductCollection(
      key: 'pores',
      title: 'Поры и чёрные точки',
      subtitle: 'Ниацинамид, BHA, LHA, цинк',
      icon: Icons.grain,
      filter: ProductFilter(
        category: _care,
        zone: _face,
        withIngredients: {'niacinamide', 'salicylic', 'lha', 'zinc'},
        anyIngredient: true,
      ),
    ),
    ProductCollection(
      key: 'free_of',
      title: 'Без отдушки и спирта',
      subtitle: 'И без ароматических аллергенов из списка ЕС',
      icon: Icons.block_outlined,
      filter: ProductFilter(
        category: _care,
        zone: _face,
        withoutIngredients: {'fragrance', 'fragrance_allergen', 'alcohol'},
      ),
    ),
  ];

  /// The products of this shelf, in catalog order.
  List<Product> productsOf(Iterable<Product> source) =>
      source.where(filter.matches).toList();
}
