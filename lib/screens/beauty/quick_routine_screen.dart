import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/core/constants/app_constants.dart';
import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/models/beauty_profile.dart';
import 'package:cosmetix/providers/auth_provider.dart';
import 'package:cosmetix/providers/catalog_provider.dart';
import 'package:cosmetix/services/beauty_test_flow.dart';
import 'package:cosmetix/services/routine_complement.dart';
import 'package:cosmetix/widgets/app_card.dart';
import 'package:cosmetix/widgets/common_widgets.dart';
import 'package:cosmetix/widgets/custom_button.dart';
import 'package:cosmetix/widgets/page_scaffold.dart';
import 'package:cosmetix/widgets/product_mini_card.dart';
import 'package:cosmetix/widgets/why_it_suits_card.dart';

/// "Routine in a minute": five quick questions (skin type, main concern,
/// fragrance, hair texture, hair type). The answers are saved to the profile,
/// then the screen shows a morning, an evening and a hair routine built from
/// the catalog by the person's own ranking (`RoutineComplement.routine`).
class QuickRoutineScreen extends StatefulWidget {
  const QuickRoutineScreen({super.key});

  @override
  State<QuickRoutineScreen> createState() => _QuickRoutineScreenState();
}

/// One answer of a question: the value saved, its title and a hint.
typedef _Option = ({String? value, String title, String hint});

class _QuickRoutineScreenState extends State<QuickRoutineScreen> {
  static const _count = 5;

  int _step = 0;
  bool _saving = false;
  bool _done = false;
  final _answers = <int, String?>{};

  static final List<(String, List<_Option>)> _questions = [
    (
      'Как кожа ведёт себя через пару часов после умывания?',
      [
        for (final o in SkinTestQuestions.skinTypeOptions)
          (value: o.$3, title: o.$3, hint: o.$2),
      ],
    ),
    (
      'Что беспокоит больше всего?',
      [
        for (final c in SkinConcern.values)
          (value: c.label, title: c.label, hint: ''),
        (value: null, title: 'Ничего особенного', hint: ''),
      ],
    ),
    (
      'Отдушка в составе',
      [
        (
          value: Preferences.fragranceFree,
          title: 'Лучше без отдушки',
          hint: 'Средства с отдушкой опустятся ниже в подборке',
        ),
        (value: null, title: 'Не важно', hint: ''),
      ],
    ),
    (
      'Какие у вас волосы?',
      [
        for (final t in AppConstants.hairTextures)
          (value: t, title: t, hint: ''),
        (value: null, title: 'Пропустить', hint: ''),
      ],
    ),
    (
      'Какие волосы у корней и по длине?',
      [
        for (final t in AppConstants.hairTypes) (value: t, title: t, hint: ''),
        (value: null, title: 'Пропустить', hint: ''),
      ],
    ),
  ];

  Future<void> _answer(String? value) async {
    setState(() => _answers[_step] = value);
    if (_step < _count - 1) {
      setState(() => _step++);
      return;
    }
    await _save();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final auth = context.read<AuthProvider>();
    final catalog = context.read<CatalogProvider>();
    final user = auth.user;
    final concern = _answers[1];
    await auth.updateBeauty(
      skinType: _answers[0],
      // the main concern is added; concerns chosen before are kept
      skinConcerns: concern == null || user == null
          ? null
          : {...user.skinConcerns, concern}.toList(),
      hairTexture: _answers[3],
      hairType: _answers[4],
      markCompleted: true,
    );
    final prefs = {...?auth.user?.preferences};
    _answers[2] == null
        ? prefs.remove(Preferences.fragranceFree)
        : prefs.add(Preferences.fragranceFree);
    await auth.updatePreferences(preferences: prefs);
    await catalog.refreshPersonalization();
    if (!mounted) return;
    setState(() {
      _saving = false;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: tr('Рутина за минуту'),
      child: _done ? const _RoutineResult() : _question(context),
    );
  }

  Widget _question(BuildContext context) {
    final pal = context.pal;
    final (title, options) = _questions[_step];
    return ListView(
      key: Key('quick-routine-q$_step'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text(
          trf('Вопрос {v0} из {v1}', {'v0': '${_step + 1}', 'v1': '$_count'}),
          style: AppTextStyles.small.copyWith(color: pal.subtext),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (_step + 1) / _count,
            minHeight: 4,
            color: AppColors.primaryDark,
            backgroundColor: pal.blushSoft,
          ),
        ),
        const SizedBox(height: 16),
        Text(tr(title), style: AppTextStyles.title),
        const SizedBox(height: 12),
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              onTap: _saving ? null : () => _answer(o.value),
              borderColor:
                  _answers.containsKey(_step) && _answers[_step] == o.value
                  ? AppColors.primaryDark
                  : null,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr(o.title), style: AppTextStyles.bodyBold),
                        if (o.hint.isNotEmpty)
                          Text(
                            tr(o.hint),
                            style: AppTextStyles.small.copyWith(
                              color: pal.subtext,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: pal.subtext),
                ],
              ),
            ),
          ),
        if (_step > 0) ...[
          const SizedBox(height: 4),
          TextButton(
            onPressed: _saving ? null : () => setState(() => _step--),
            child: Text(tr('Назад')),
          ),
        ],
        if (_saving)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}

/// The routines built from the saved profile.
class _RoutineResult extends StatelessWidget {
  const _RoutineResult();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final catalog = context.watch<CatalogProvider>();
    final ranked = catalog.recommend(catalog.products);
    final parts = [
      ('Утро', RoutineComplement.morning),
      ('Вечер', RoutineComplement.evening),
      ('Волосы', RoutineComplement.hair),
    ];
    return ListView(
      key: const Key('quick-routine-result'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text(
          tr(
            'Подборка из каталога по вашим ответам: по одному средству на шаг, без конфликта активов между ними. Ответы сохранены в профиле.',
          ),
          style: AppTextStyles.small.copyWith(color: pal.subtext),
        ),
        for (final (title, steps) in parts) ...[
          SectionTitle(tr(title)),
          ..._picks(context, title, RoutineComplement.routine(steps, ranked)),
        ],
        const SizedBox(height: 16),
        Text(
          tr(
            'Это не медицинская рекомендация. При раздражении или заболеваниях кожи обратитесь к дерматологу.',
          ),
          style: AppTextStyles.small.copyWith(color: pal.subtext),
        ),
        const SizedBox(height: 16),
        CustomButton(
          label: tr('Готово'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }

  List<Widget> _picks(
    BuildContext context,
    String part,
    List<ComplementPick> picks,
  ) {
    if (picks.isEmpty) {
      return [
        Text(
          tr('В каталоге пока нет подходящих средств для этих шагов.'),
          style: AppTextStyles.small.copyWith(color: context.pal.subtext),
        ),
      ];
    }
    return [
      for (final k in picks)
        KeyedSubtree(
          // the same cleanser can be in the morning and in the evening
          key: Key('quick-routine-$part-${k.step.name}-${k.product.id}'),
          child: ProductMiniCard(
            productId: k.product.id,
            note: [
              trf('Шаг: {v0}', {'v0': tr(k.step.label)}),
              if (k.recommendation.reasons.isNotEmpty)
                WhyItSuitsCard.reasonText(k.recommendation.reasons.first),
            ].join('\n'),
          ),
        ),
    ];
  }
}
