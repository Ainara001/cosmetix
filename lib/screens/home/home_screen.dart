import 'package:cosmetix/core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/core/utils/ui_helpers.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/providers/auth_provider.dart';
import 'package:cosmetix/providers/catalog_provider.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'package:cosmetix/routes/route_args.dart';
import 'package:cosmetix/widgets/common_widgets.dart';
import 'package:cosmetix/widgets/photo_tile.dart';
import 'package:cosmetix/widgets/product_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// (catalog category, icon, label of the pill: always the whole word)
  static const _categories = [
    ('Макияж', 'cat_makeup', 'Макияж'),
    ('Уход за лицом', 'cat_care', 'Уход за лицом'),
    ('Парфюмерия', 'cat_perfume', 'Парфюмерия'),
    ('Тело и ванна', 'cat_body', 'Тело и ванна'),
    ('Волосы', 'cat_hair', 'Волосы'),
    ('Подарки', 'cat_gift', 'Подарки'),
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
            const SizedBox(height: 14),
            const _Banner(),
            const SizedBox(height: 16),
            const _CategoryIcons(categories: _categories),
            const SizedBox(height: 16),
            const _CategoryTiles(),
            SectionTitle(tr('Мои инструменты')),
            const _Tools(),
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

/// The home banner: the try-on, the main feature, over a photo of lip
/// glosses (assets/photos/tube.jpg, Pexels licence). It points to a real
/// feature, never to a promotion. Flat: no shadow, no gradient; the words sit
/// on a plain white panel so they read on any photo.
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
        height: 156,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: pal.pinkSoft,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/photos/tube.jpg',
              fit: BoxFit.cover,
              cacheWidth: 900,
              errorBuilder: (_, _, _) => const SizedBox(),
            ),
            Positioned(
              left: 12,
              bottom: 12,
              right: 60,
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // the panel is white in both themes: dark text
                          Text(
                            tr('Примерка макияжа'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyBold.copyWith(
                              color: const Color(0xFF1E1A1C),
                            ),
                          ),
                          Text(
                            tr('Примерьте макияж на своё фото'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              color: const Color(0xFF6A6265),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: AppColors.primaryDark,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row of round category icons with their names under them (the catalog
/// opens on that category). Scrolls when it does not fit.
class _CategoryIcons extends StatelessWidget {
  const _CategoryIcons({required this.categories});

  final List<(String, String, String)> categories;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final scale = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: 64 + 8 + scale.scale(11 * 1.25 * 2) + 2,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, i) {
          final c = categories[i];
          // wide enough for "Парфюмерия" on one line: a word is never
          // broken in the middle
          return SizedBox(
            width: 82,
            child: InkWell(
              key: Key('home-cat-${c.$1}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.pushNamed(
                context,
                AppRoutes.catalog,
                arguments: CatalogArgs(category: c.$1),
              ),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: pal.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: pal.border),
                    ),
                    child: Image.asset(
                      'assets/icons/${c.$2}.png',
                      width: 36,
                      height: 36,
                      cacheWidth: 144,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.spa_outlined, color: pal.accent),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(c.$3),
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: pal.text,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Four big photo tiles of the main categories, two per row. The photos are
/// the app's generic ones (assets/photos, licences in CREDITS.txt), not
/// products of the catalog; the name of the category is always written.
class _CategoryTiles extends StatelessWidget {
  const _CategoryTiles();

  static const tiles = [
    'Макияж',
    'Уход за лицом',
    'Парфюмерия',
    'Тело и ванна',
  ];

  @override
  Widget build(BuildContext context) {
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.25,
      ),
      children: [
        for (final t in tiles)
          PhotoTile(
            key: Key('home-tile-$t'),
            photo: categoryPhoto(t)!,
            label: tr(t),
            onTap: () => Navigator.pushNamed(
              context,
              AppRoutes.catalog,
              arguments: CatalogArgs(category: t),
            ),
          ),
      ],
    );
  }
}

/// The personal tools in one row of small chips (they used to fill six big
/// tiles before the products).
class _Tools extends StatelessWidget {
  const _Tools();

  @override
  Widget build(BuildContext context) {
    final hasProfile = context.watch<CatalogProvider>().hasProfile;
    final pal = context.pal;
    final items = <(IconData, String, VoidCallback)>[
      (
        Icons.face_retouching_natural_outlined,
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
        Icons.document_scanner_outlined,
        'Проверка состава',
        () => Navigator.pushNamed(context, AppRoutes.scan),
      ),
      (
        Icons.healing_outlined,
        'Дневник реакций',
        () => Navigator.pushNamed(context, AppRoutes.reactions),
      ),
      (
        Icons.wb_twilight_outlined,
        'Мой уход',
        () => Navigator.pushNamed(context, AppRoutes.care),
      ),
      (
        Icons.shopping_bag_outlined,
        'Косметичка',
        () => Navigator.pushNamed(context, AppRoutes.bag),
      ),
    ];
    return SizedBox(
      height: 40 + MediaQuery.textScalerOf(context).scale(14) - 14,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final it = items[i];
          return Material(
            color: pal.surface,
            shape: StadiumBorder(side: BorderSide(color: pal.border)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: it.$3,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(it.$1, size: 18, color: pal.accent),
                    const SizedBox(width: 6),
                    Text(
                      tr(it.$2),
                      maxLines: 1,
                      style: AppTextStyles.small.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
