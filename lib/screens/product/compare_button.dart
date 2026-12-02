import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/utils/ui_helpers.dart';
import 'package:cosmetix/providers/compare_provider.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'package:cosmetix/services/product_comparison.dart';

/// "Compare": adds the product to the comparison (up to three) and opens it
/// once there are two or more.
class CompareButton extends StatelessWidget {
  const CompareButton({super.key, required this.productId});

  final int productId;

  @override
  Widget build(BuildContext context) {
    final CompareProvider c;
    try {
      c = context.watch<CompareProvider>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    final inList = c.contains(productId);
    final n = c.ids.length;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            key: const Key('compare-toggle'),
            icon: Icon(inList ? Icons.check : Icons.compare_arrows, size: 18),
            label: Text(
              inList
                  ? trf('В сравнении ({n}/{m})', {
                      'n': n,
                      'm': ProductComparison.maxItems,
                    })
                  : tr('Сравнить'),
            ),
            onPressed: () {
              if (!c.toggle(productId)) {
                showMessage(
                  context,
                  tr(
                    'Сравнивать можно до трёх товаров. Уберите один из списка.',
                  ),
                  type: MessageType.warning,
                );
              }
            },
          ),
          if (n >= 2)
            TextButton(
              key: const Key('compare-open'),
              onPressed: () => Navigator.pushNamed(context, AppRoutes.compare),
              child: Text(tr('Открыть сравнение')),
            ),
        ],
      ),
    );
  }
}
