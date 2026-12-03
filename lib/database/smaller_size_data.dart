import 'dart:convert';

import 'package:flutter/services.dart';

/// A smaller size of a catalog product, sold as its own card in a shop
/// (`assets/catalog/smaller_sizes.json`): a way to try a product before the
/// full size. Only checked prices are listed; nothing here is guessed.
class SmallerSize {
  const SmallerSize({
    required this.productKey,
    required this.volumeText,
    required this.store,
    required this.city,
    required this.price,
    required this.url,
    required this.checkedAt,
    required this.source,
  });

  /// `brand|name` of the catalog product.
  final String productKey;
  final String volumeText;
  final String store;
  final String city;

  /// Tenge, the median of the sellers of the card.
  final int price;
  final String url;

  /// Epoch milliseconds of the check.
  final int checkedAt;
  final String source;

  static const asset = 'assets/catalog/smaller_sizes.json';

  /// Reads and checks the list; a row without a price, a date, a size or an
  /// https link is refused (the file is fixed, so this is a build error).
  static List<SmallerSize> parse(String json) {
    final doc = jsonDecode(json) as Map<String, Object?>;
    final out = <SmallerSize>[];
    for (final raw in doc['items']! as List) {
      final j = raw as Map<String, Object?>;
      String text(String k) {
        final v = j[k];
        if (v is! String || v.trim().isEmpty) {
          throw FormatException('smaller_sizes.json: "$k" is missing', j);
        }
        return v.trim();
      }

      final price = j['price'];
      if (price is! int || price <= 0) {
        throw FormatException('smaller_sizes.json: no price', j);
      }
      final url = text('url');
      if (!url.startsWith('https://')) {
        throw FormatException('smaller_sizes.json: the link is not https', j);
      }
      out.add(
        SmallerSize(
          productKey: text('product'),
          volumeText: text('volume_text'),
          store: text('store'),
          city: text('city'),
          price: price,
          url: url,
          checkedAt: DateTime.parse(text('checked_at')).millisecondsSinceEpoch,
          source: text('source'),
        ),
      );
    }
    return out;
  }

  static Future<List<SmallerSize>>? _cache;

  static Future<List<SmallerSize>> load() =>
      _cache ??= rootBundle.loadString(asset).then(parse);

  /// The smaller sizes of one product (`brand|name`).
  static Future<List<SmallerSize>> of(String productKey) async => [
    for (final s in await load())
      if (s.productKey == productKey) s,
  ];
}
