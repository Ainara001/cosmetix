import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/core/utils/formatters.dart';
import 'package:cosmetix/providers/catalog_provider.dart';
import 'package:cosmetix/providers/compare_provider.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'package:cosmetix/services/product_comparison.dart';
import 'package:cosmetix/widgets/app_card.dart';
import 'package:cosmetix/widgets/common_widgets.dart';
import 'package:cosmetix/widgets/page_scaffold.dart';
import 'package:cosmetix/widgets/product_kind_card.dart';
import 'package:cosmetix/widgets/why_it_suits_card.dart';

/// Two or three products side by side, with the differences in words.
class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final compare = context.watch<CompareProvider>();
    final catalog = context.watch<CatalogProvider>();
    final products = [for (final id in compare.ids) ?catalog.byId(id)];
    final r = ProductComparison.compare(
      products,
      fitOf: catalog.recommendationFor,
      blacklisted: catalog.isBlacklisted,
    );
    final pal = context.pal;
    return PageScaffold(
      title: tr('Сравнение товаров'),
      showNav: false,
      child: products.length < 2
          ? EmptyState(
              icon: Icons.compare_arrows,
              title: tr('Добавьте ещё товар: сравнивать можно 2–3 товара.'),
            )
          : ListView(
              key: const Key('compare-list'),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                AppCard(
                  key: const Key('compare-notes'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Чем отличаются'), style: AppTextStyles.subtitle),
                      const SizedBox(height: 6),
                      for (final n in r.notes)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• ${_note(n)}',
                            style: AppTextStyles.small,
                          ),
                        ),
                      Text(
                        tr(
                          'Сравнение по составу (INCI), проверенным ценам и вашему профилю; концентрации производители не публикуют.',
                        ),
                        style: AppTextStyles.caption.copyWith(
                          color: pal.subtext,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                for (final i in r.items) ...[
                  _column(context, r, i),
                  const SizedBox(height: 10),
                ],
                TextButton(
                  key: const Key('compare-clear'),
                  onPressed: compare.clear,
                  child: Text(tr('Очистить сравнение')),
                ),
              ],
            ),
    );
  }

  static String _actives(Iterable<String> codes) =>
      [for (final c in codes) ProductKindCard.activeLabel(c) ?? c].join(', ');

  static String _note(ComparisonNote n) => trf(tr(n.template), {
    for (final e in n.values.entries)
      e.key: e.value is List
          ? _actives((e.value as List).cast<String>())
          : e.value,
  });

  Widget _column(BuildContext context, ComparisonResult r, ComparedProduct i) {
    final pal = context.pal;
    final p = i.product;
    final form = i.kind.form;
    Widget row(String k, String v, {Color? colour}) => Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$k: ',
              style: AppTextStyles.small.copyWith(color: pal.subtext),
            ),
            TextSpan(
              text: v,
              style: AppTextStyles.small.copyWith(color: colour),
            ),
          ],
        ),
      ),
    );
    final only = r.uniqueActives(i);
    return AppCard(
      key: Key('compare-item-${p.id}'),
      onTap: () =>
          Navigator.pushNamed(context, AppRoutes.product, arguments: p.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(i.title, style: AppTextStyles.bodyBold)),
              IconButton(
                key: Key('compare-remove-${p.id}'),
                tooltip: tr('Убрать из сравнения'),
                icon: const Icon(Icons.close),
                onPressed: () => context.read<CompareProvider>().toggle(p.id),
              ),
            ],
          ),
          row(
            tr('Тип'),
            form == null ? tr('не определён') : ProductKindCard.formLabel(form),
          ),
          if (i.kind.purposes.isNotEmpty)
            row(
              tr('Назначение'),
              i.kind.purposes.map(ProductKindCard.purposeLabel).join(', '),
            ),
          row(
            tr('Активы'),
            i.actives.isEmpty ? tr('не найдены') : _actives(i.actives),
          ),
          if (only.isNotEmpty) row(tr('Только у него'), _actives(only)),
          row(
            tr('Цена'),
            p.hasPrice ? Formatters.price(p.price) : tr('Цена не подтверждена'),
            colour: p.hasPrice ? null : AppColors.warning,
          ),
          if (i.blacklisted)
            row(
              tr('Чёрный список'),
              tr('есть компонент из вашего списка'),
              colour: AppColors.sale,
            ),
          if (i.fit != null) ...[
            row(tr('Совпадение с профилем'), '${i.fit!.matchPercent}%'),
            for (final reason in i.fit!.reasons.take(3))
              Text(
                '· ${WhyItSuitsCard.reasonText(reason)}',
                style: AppTextStyles.caption,
              ),
          ],
        ],
      ),
    );
  }
}
