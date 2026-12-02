import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/models/product.dart';
import 'package:cosmetix/models/recommendation.dart';
import 'package:cosmetix/providers/auth_provider.dart';
import 'package:cosmetix/providers/catalog_provider.dart';
import 'package:cosmetix/repositories/feedback_repository.dart';
import 'package:cosmetix/widgets/app_card.dart';

/// Adaptive Beauty Profile on the product page: did it suit you, did you like
/// the shade, do you want similar ones. The answers stay on the phone and
/// change the order of the next picks (each change is shown as a reason).
class ProductFeedbackCard extends StatefulWidget {
  const ProductFeedbackCard({super.key, required this.product});

  final Product product;

  @override
  State<ProductFeedbackCard> createState() => _ProductFeedbackCardState();
}

class _ProductFeedbackCardState extends State<ProductFeedbackCard> {
  ProductFeedback? _f;
  FeedbackRepository? _repo;
  int? _user;

  bool get _hasShade =>
      widget.product.shade != null || widget.product.category == 'Макияж';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final auth = context.read<AuthProvider>();
      if (auth.user == null) return;
      _user = auth.userId;
      _repo = FeedbackRepository(context.read<DatabaseHelper>());
      final f = await _repo!.of(_user!, widget.product.id);
      if (mounted) {
        setState(() => _f = f ?? ProductFeedback(productId: widget.product.id));
      }
    } on ProviderNotFoundException {
      return;
    }
  }

  Future<void> _save(ProductFeedback f) async {
    setState(() => _f = f);
    final repo = _repo, user = _user;
    if (repo == null || user == null) return;
    await repo.save(user, f);
    if (!mounted) return;
    try {
      await context.read<CatalogProvider>().refreshPersonalization();
    } on ProviderNotFoundException {
      // a screen without the catalog (tests)
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _f;
    if (f == null) return const SizedBox.shrink();
    final pal = context.pal;
    Widget question(
      String key,
      String text,
      bool? value,
      ProductFeedback Function(bool?) set,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(child: Text(tr(text), style: AppTextStyles.small)),
          for (final (label, v) in [('Да', true), ('Нет', false)])
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: ChoiceChip(
                key: Key('feedback-$key-${v ? 'yes' : 'no'}'),
                label: Text(tr(label)),
                selected: value == v,
                // a second tap takes the answer back
                onSelected: (_) => _save(set(value == v ? null : v)),
              ),
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        key: const Key('product-feedback'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Ваш отзыв для подборок'), style: AppTextStyles.subtitle),
            const SizedBox(height: 8),
            question(
              'suited',
              'Средство вам подошло?',
              f.suited,
              (v) => f.copyWith(suited: v),
            ),
            if (_hasShade)
              question(
                'shade',
                'Оттенок понравился?',
                f.shadeLiked,
                (v) => f.copyWith(shadeLiked: v),
              ),
            question(
              'similar',
              'Показывать похожие?',
              f.wantSimilar,
              (v) => f.copyWith(wantSimilar: v),
            ),
            Text(
              tr(
                'Ответы хранятся только на телефоне и меняют порядок подборок; причина видна в «Почему подходит».',
              ),
              style: AppTextStyles.caption.copyWith(color: pal.subtext),
            ),
          ],
        ),
      ),
    );
  }
}
