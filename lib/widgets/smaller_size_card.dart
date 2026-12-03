import 'package:flutter/material.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/core/utils/formatters.dart';
import 'package:cosmetix/database/smaller_size_data.dart';
import 'package:cosmetix/widgets/app_card.dart';
import 'package:cosmetix/widgets/offer_widgets.dart';

/// "A smaller size to try": the checked smaller cards of this product in a
/// shop, with the size, the median price and the check date. Nothing is shown
/// when there is none.
class SmallerSizeCard extends StatelessWidget {
  const SmallerSizeCard({super.key, required this.productKey, this.items});

  /// `brand|name` of the product.
  final String productKey;

  /// For tests; the bundled list is read otherwise.
  final List<SmallerSize>? items;

  @override
  Widget build(BuildContext context) {
    final given = items;
    if (given != null) return _list(context, given);
    return FutureBuilder<List<SmallerSize>>(
      future: SmallerSize.of(productKey),
      builder: (context, snap) => _list(context, snap.data ?? const []),
    );
  }

  Widget _list(BuildContext context, List<SmallerSize> all) {
    final mine = [
      for (final s in all)
        if (s.productKey == productKey) s,
    ];
    if (mine.isEmpty) return const SizedBox.shrink();
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        key: const Key('smaller-size'),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.science_outlined, size: 18, color: pal.accent),
                const SizedBox(width: 6),
                Text(
                  tr('Меньший объём, чтобы попробовать'),
                  style: AppTextStyles.bodyBold,
                ),
              ],
            ),
            for (final s in mine) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${s.volumeText} · ${tr(s.store)}',
                          style: AppTextStyles.small,
                        ),
                        Text(
                          trf('Медиана цен продавцов, {city}', {
                            'city': tr(s.city),
                          }),
                          style: AppTextStyles.caption.copyWith(
                            color: pal.subtext,
                          ),
                        ),
                        OfferCheckedText(checkedAt: s.checkedAt),
                      ],
                    ),
                  ),
                  Text(
                    Formatters.price(s.price),
                    style: AppTextStyles.bodyBold.copyWith(color: pal.accent),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
