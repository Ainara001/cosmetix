import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/colour/colour_difference.dart';
import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/features/virtual_makeup/virtual_makeup.dart';
import 'package:cosmetix/repositories/try_on_repository.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'package:cosmetix/services/shade_matching/shade_finder.dart';
import 'package:cosmetix/widgets/app_card.dart';

/// Smart Shade Finder on the product page: shades of OTHER brands closest to
/// this one (CIEDE2000). Hidden when the shade has no colour or nothing is
/// close enough; every colour that is only an estimate is said to be one.
class SimilarShadesSection extends StatefulWidget {
  const SimilarShadesSection({
    super.key,
    required this.productId,
    this.catalog,
  });

  final int productId;

  /// For tests; the app's database otherwise.
  final TryOnCatalog? catalog;

  @override
  State<SimilarShadesSection> createState() => _SimilarShadesSectionState();
}

class _SimilarShadesSectionState extends State<SimilarShadesSection> {
  List<SimilarShade> _similar = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  static ShadeRef? _ref(TryOnItem i) {
    final c = i.colour;
    if (c == null) return null;
    final shade = i.shadeLabel;
    return ShadeRef(
      productId: i.productId,
      brand: i.brand,
      title: shade == null
          ? '${i.brand} ${i.name}'
          : '${i.brand} ${i.lineName} · $shade',
      kind: i.kind.name,
      colour: c,
      approximate: i.isApproximate,
    );
  }

  Future<void> _load() async {
    try {
      final cat =
          widget.catalog ?? TryOnRepository(context.read<DatabaseHelper>());
      final item = await cat.item(widget.productId);
      if (item == null) return;
      final ref = _ref(item);
      if (ref == null) return;
      final pool = [for (final i in await cat.all(item.kind)) ?_ref(i)];
      final r = ShadeFinder.similar(ref, pool);
      if (mounted) setState(() => _similar = r);
    } catch (_) {
      // an extra on the page: without it the page still works
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_similar.isEmpty) return const SizedBox.shrink();
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        key: const Key('similar-shades'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Похожие оттенки других брендов'),
              style: AppTextStyles.subtitle,
            ),
            const SizedBox(height: 6),
            for (final s in _similar)
              InkWell(
                key: Key('similar-shade-${s.shade.productId}'),
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.product,
                  arguments: s.shade.productId,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      CircleAvatar(backgroundColor: s.shade.colour, radius: 12),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.shade.title, style: AppTextStyles.bodyBold),
                            Text(
                              [
                                tr(_closeness(s.deltaE)),
                                switch (s.lightness) {
                                  Lightness.lighter => tr('светлее'),
                                  Lightness.darker => tr('темнее'),
                                  Lightness.close => tr('близко по светлоте'),
                                },
                                switch (s.hueShift) {
                                  HueShift.pinker => tr('розовее'),
                                  HueShift.yellower => tr('желтее'),
                                  HueShift.close => tr('близко по оттенку'),
                                },
                                'ΔE00 ${s.deltaE.toStringAsFixed(1)}',
                              ].join(' · '),
                              style: AppTextStyles.caption.copyWith(
                                color: pal.subtext,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            if (_similar.any((s) => s.approximate))
              Text(
                tr(
                  'Цвета оттенков — оценка по изображениям, а не измерение: сравнение приблизительное.',
                ),
                key: const Key('similar-shades-approx'),
                style: AppTextStyles.caption.copyWith(color: AppColors.warning),
              ),
          ],
        ),
      ),
    );
  }

  /// The words of the shade matching, about another shade instead of the skin.
  static String _closeness(double d) {
    if (d < 2) return 'Почти тот же цвет';
    if (d < 5) return 'Близкий цвет';
    return 'Заметно отличается';
  }
}
