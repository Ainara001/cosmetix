import 'package:cosmetix/core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/core/utils/ui_helpers.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/product_collection.dart';
import 'package:cosmetix/providers/auth_provider.dart';
import 'package:cosmetix/providers/catalog_provider.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'package:cosmetix/routes/route_args.dart';
import 'package:cosmetix/widgets/app_card.dart';
import 'package:cosmetix/widgets/common_widgets.dart';
import 'package:cosmetix/widgets/product_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// (catalog category, icon, label of the pill: always the whole word)
  static const _categories = [
    ('Макияж', Icons.brush_outlined, 'Макияж'),
    ('Уход за лицом', Icons.water_drop_outlined, 'Уход за лицом'),
    ('Парфюмерия', Icons.local_florist_outlined, 'Парфюмерия'),
    ('Тело и ванна', Icons.bathtub_outlined, 'Тело и ванна'),
    ('Волосы', Icons.content_cut, 'Волосы'),
    ('Подарки', Icons.card_giftcard, 'Подарки'),
  ];

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final pal = context.pal;
    final recommended = catalog.recommendedForYou();
    final featured = catalog.collapseLines(catalog.featured);

    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => catalog.load(_userId(context)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          children: [
            // search entry
            InkWell(
              onTap: () => Navigator.pushNamed(context, AppRoutes.search),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: pal.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: pal.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search, color: pal.subtext),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tr('Поиск брендов, косметики, оттенков...'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: pal.subtext, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // shopping first: categories, then the offer, then the personal tools
            SizedBox(
              height: 46,
              // runs to the screen edge, so the last pill is visibly cut off:
              // the row obviously scrolls
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: _categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final c = _categories[i];
                  return Material(
                    color: pal.surface,
                    shape: StadiumBorder(side: BorderSide(color: pal.border)),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => Navigator.pushNamed(
                        context,
                        AppRoutes.catalog,
                        arguments: CatalogArgs(category: c.$1),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 16, 0),
                        child: Row(
                          children: [
                            // thin outline icons: minimal, one colour
                            Icon(c.$2, size: 20, color: pal.text),
                            const SizedBox(width: 8),
                            Text(
                              tr(c.$3),
                              maxLines: 1,
                              style: AppTextStyles.bodyBold,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            const _Banner(),
            const SizedBox(height: 12),
            const _QuickAccess(),
            const SizedBox(height: 8),
            const _QuickRoutineCard(),
            const _Collections(),
            if (recommended.isNotEmpty) ...[
              SectionTitle(
                tr('Рекомендуем вам'),
                trailing: LinkText(
                  tr('Все'),
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.catalog,
                    arguments: const CatalogArgs(),
                  ),
                ),
              ),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: productGridDelegate(context, extent: 262),
                itemCount: recommended.length,
                itemBuilder: (context, i) => _card(
                  context,
                  catalog,
                  recommended[i].product,
                  match: recommended[i].matchPercent,
                ),
              ),
            ],
            SectionTitle(
              tr('Популярное'),
              trailing: LinkText(
                tr('Весь каталог'),
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.catalog,
                  arguments: const CatalogArgs(),
                ),
              ),
            ),
            if (catalog.loading && catalog.products.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (catalog.error != null)
              ErrorState(
                message: catalog.error!,
                onRetry: () => catalog.load(_userId(context)),
              )
            else if (catalog.products.isEmpty)
              EmptyState(
                icon: Icons.inventory_2_outlined,
                title: tr('Каталог пуст'),
                subtitle: tr('Товары пока не добавлены'),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: productGridDelegate(context, extent: 240),
                itemCount: featured.length,
                itemBuilder: (context, i) =>
                    _card(context, catalog, featured[i]),
              ),
          ],
        ),
      ),
    );
  }

  static int _userId(BuildContext context) =>
      context.read<AuthProvider>().userId;

  Widget _card(
    BuildContext context,
    CatalogProvider catalog,
    Product p, {
    int? match,
  }) => lineCard(
    catalog,
    p,
    footer: match == null ? null : MatchBadge(percent: match),
    onTap: () =>
        Navigator.pushNamed(context, AppRoutes.product, arguments: p.id),
    onFavorite: () async {
      final state = await catalog.toggleFavorite(p.id);
      if (state != null && context.mounted) {
        showMessage(
          context,
          state ? tr('Добавлено в избранное') : tr('Удалено из избранного'),
          type: state ? MessageType.success : MessageType.info,
        );
      }
    },
  );
}

/// The home banner points to a real feature (the try-on), not to a promotion:
/// the app has no verified discounts, and the old stock photo showed another
/// brand's products that are not in the catalog. Flat: no photo, no gradient.
class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return InkWell(
      key: const Key('home-try-on-banner'),
      onTap: () => Navigator.pushNamed(context, AppRoutes.virtualMakeup),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        // minimal: white with a thin border
        decoration: BoxDecoration(
          color: pal.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: pal.border),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: pal.surface,
                shape: BoxShape.circle,
                border: Border.all(color: pal.accent, width: 1.5),
              ),
              child: Icon(
                Icons.face_retouching_natural,
                color: pal.accent,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Примерка макияжа'),
                    style: AppTextStyles.bodyBold.copyWith(color: pal.text),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr('Примерьте макияж на своё фото'),
                    style: AppTextStyles.small.copyWith(color: pal.subtext),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: pal.accent),
          ],
        ),
      ),
    );
  }
}

/// Ready-made shelves picked by composition (see [ProductCollection]). A shelf
/// with too few products in the catalog is left out; with none left, so is
/// the whole section.
class _Collections extends StatelessWidget {
  const _Collections();

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final pal = context.pal;
    final shown = [
      for (final c in ProductCollection.all)
        (c, catalog.collapseLines(c.productsOf(catalog.products)).length),
    ].where((e) => e.$2 >= ProductCollection.minProducts).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          tr('Подборки по составу'),
          padding: const EdgeInsets.only(top: 18, bottom: 2),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            tr(
              'Собраны по опубликованному составу, а не по отзывам о результате',
            ),
            style: AppTextStyles.caption.copyWith(color: pal.subtext),
          ),
        ),
        // one scrolling row, like the category pills above: four shelves take
        // one line of the screen, not two. The row is as tall as its tallest
        // card, so Kazakh texts and a large system font never overflow.
        SingleChildScrollView(
          key: const Key('home-collections-row'),
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  SizedBox(width: 190, child: _card(context, shown[i])),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, (ProductCollection, int) e) {
    final (c, count) = e;
    final pal = context.pal;
    return AppCard(
      key: Key('home-collection-${c.key}'),
      radius: 16,
      padding: const EdgeInsets.all(12),
      onTap: () => Navigator.pushNamed(
        context,
        AppRoutes.catalog,
        arguments: CatalogArgs(filter: c.filter, title: c.title),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: pal.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: pal.accent),
                ),
                child: Icon(c.icon, size: 16, color: pal.accent),
              ),
              const SizedBox(width: 8),
              // a longer label (kk, en, large system font) shrinks a little
              // instead of running out of the card; the number stays visible
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    trf('Товаров: {v0}', {'v0': count}),
                    maxLines: 1,
                    style: AppTextStyles.small.copyWith(
                      color: pal.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr(c.title),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyBold.copyWith(color: pal.text),
          ),
          const SizedBox(height: 2),
          Text(
            tr(c.subtitle),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.small.copyWith(color: pal.subtext),
          ),
        ],
      ),
    );
  }
}

/// Six shortcuts to the main personal tools (search is the field above).
/// Entry to the quick test "routine in a minute".
class _QuickRoutineCard extends StatelessWidget {
  const _QuickRoutineCard();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return AppCard(
      key: const Key('home-quick-routine'),
      onTap: () => Navigator.pushNamed(context, AppRoutes.quickRoutine),
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: pal.pinkSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.timer_outlined, size: 19, color: pal.text),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Рутина за минуту'), style: AppTextStyles.bodyBold),
                Text(
                  tr('5 вопросов — уход на утро, вечер и для волос'),
                  style: AppTextStyles.small.copyWith(color: pal.subtext),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: pal.subtext),
        ],
      ),
    );
  }
}

class _QuickAccess extends StatelessWidget {
  const _QuickAccess();

  @override
  Widget build(BuildContext context) {
    final hasProfile = context.watch<CatalogProvider>().hasProfile;
    final items = <(IconData, String, VoidCallback)>[
      (
        Icons.person_outline,
        'Бьюти-профиль',
        () => Navigator.pushNamed(context, AppRoutes.beautyProfile),
      ),
      (
        Icons.auto_awesome_outlined,
        'Рекомендации',
        // without a Beauty Profile there is nothing to personalize yet
        () => hasProfile
            ? Navigator.pushNamed(
                context,
                AppRoutes.catalog,
                arguments: const CatalogArgs(),
              )
            : Navigator.pushNamed(context, AppRoutes.colorTest),
      ),
      (
        Icons.qr_code_scanner,
        'Проверка состава',
        () => Navigator.pushNamed(context, AppRoutes.scan),
      ),
      (
        Icons.edit_note,
        'Дневник реакций',
        () => Navigator.pushNamed(context, AppRoutes.reactions),
      ),
      (
        Icons.spa_outlined,
        'Мой уход',
        () => Navigator.pushNamed(context, AppRoutes.care),
      ),
      (
        Icons.inventory_2_outlined,
        'Косметичка',
        () => Navigator.pushNamed(context, AppRoutes.bag),
      ),
    ];
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        // a label of two lines grows with the system font size
        mainAxisExtent: 36 + MediaQuery.textScalerOf(context).scale(40),
      ),
      children: [
        for (final i in items)
          AppCard(
            onTap: i.$3,
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: context.pal.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.pal.border),
                  ),
                  child: Icon(i.$1, size: 19, color: context.pal.text),
                ),
                const SizedBox(width: 10),
                // whole words wrap onto the second line, nothing is cut inside
                Expanded(
                  child: Text(
                    tr(i.$2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.small.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
