import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/database/database_helper.dart';
import 'package:cosmetix/providers/auth_provider.dart';
import 'package:cosmetix/providers/catalog_provider.dart';
import 'package:cosmetix/repositories/foundation_shade_repository.dart';
import 'package:cosmetix/routes/app_routes.dart';
import 'package:cosmetix/services/shade_matching/shade_matcher.dart';
import 'package:cosmetix/services/skin_colour/colour_science.dart';
import 'package:cosmetix/widgets/app_card.dart';
import 'package:cosmetix/widgets/common_widgets.dart';
import 'package:cosmetix/widgets/custom_button.dart';
import 'package:cosmetix/widgets/page_scaffold.dart';

/// Foundation shade matching: the skin colour estimated from the person's
/// last photo against the catalog shades with a colour (CIEDE2000). Works
/// without any language model.
class ShadeMatchScreen extends StatefulWidget {
  const ShadeMatchScreen({super.key, this.skin, this.complexion});

  /// For tests: the skin colour and the catalog shades instead of the stored
  /// ones.
  final Lab? skin;
  final List<ComplexionInfo>? complexion;

  @override
  State<ShadeMatchScreen> createState() => _ShadeMatchScreenState();
}

class _ShadeMatchScreenState extends State<ShadeMatchScreen> {
  Lab? _skin;
  DateTime? _at;
  List<ComplexionInfo> _complexion = const [];
  bool _loading = true;
  String? _coverage;
  String? _finish;
  final _budget = TextEditingController();
  ShadeMatchResult? _result;

  static const _coverages = {
    'sheer': 'Прозрачное',
    'light': 'Лёгкое',
    'medium': 'Среднее',
    'full': 'Плотное',
  };
  static const _finishes = {
    'matte': 'Матовый',
    'natural': 'Естественный',
    'radiant': 'Сияющий',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _budget.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    Lab? skin = widget.skin;
    DateTime? at;
    var complexion = widget.complexion;
    try {
      if (skin == null) {
        final s = await context.read<AuthProvider>().skinColour();
        if (s != null) {
          skin = Lab(s.l, s.a, s.b);
          at = s.at;
        }
      }
      if (!mounted) return;
      complexion ??= await FoundationShadeRepository(
        context.read<DatabaseHelper>(),
      ).all();
    } catch (_) {
      complexion ??= const [];
    }
    if (!mounted) return;
    setState(() {
      _skin = skin;
      _at = at;
      _complexion = complexion ?? const [];
      _loading = false;
    });
  }

  void _run() {
    FocusScope.of(context).unfocus();
    final skin = _skin;
    if (skin == null) return;
    CatalogProvider? catalog;
    try {
      catalog = context.read<CatalogProvider>();
    } on ProviderNotFoundException {
      catalog = null;
    }
    final candidates = <ShadeCandidate>[];
    for (final info in _complexion) {
      final p = catalog?.byId(info.productId);
      for (final s in info.shades) {
        candidates.add(
          ShadeCandidate(
            productId: info.productId,
            productName: p == null
                ? '#${info.productId}'
                : '${p.brand} ${p.name}',
            price: p?.price ?? 0,
            blacklisted: catalog?.isBlacklisted(info.productId) ?? false,
            info: info,
            shade: s,
          ),
        );
      }
    }
    setState(() {
      _result = ShadeMatcher.match(
        ShadeNeed(
          skin: skin,
          coverage: _coverage,
          finish: _finish,
          budget: int.tryParse(_budget.text.trim()) ?? 0,
        ),
        candidates,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return PageScaffold(
      title: tr('Подбор тона'),
      showNav: false,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Text(
                  tr(
                    'Оттенки сравниваются с цветом вашей кожи по формуле CIEDE2000, без ИИ. Цвет на фото приблизительный: свет и камера его меняют.',
                  ),
                  key: const Key('shade-warning'),
                  style: AppTextStyles.small.copyWith(color: pal.subtext),
                ),
                const SizedBox(height: 12),
                if (_skin == null) ..._noSkin(context) else ..._form(context),
              ],
            ),
    );
  }

  List<Widget> _noSkin(BuildContext context) => [
    AppCard(
      key: const Key('shade-no-skin'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Нет оценки цвета кожи'), style: AppTextStyles.subtitle),
          const SizedBox(height: 6),
          Text(
            tr(
              'Пройдите бьюти-тест с фото: цвет кожи оценивается на телефоне, фото не сохраняется.',
            ),
            style: AppTextStyles.small,
          ),
          const SizedBox(height: 10),
          CustomButton(
            label: tr('Пройти бьюти-тест'),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.colorTest),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _form(BuildContext context) {
    final s = _skin!;
    final pal = context.pal;
    return [
      AppCard(
        key: const Key('shade-skin'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Оценка цвета вашей кожи'), style: AppTextStyles.subtitle),
            const SizedBox(height: 6),
            Text(
              'L* ${s.l.toStringAsFixed(1)} · a* ${s.a.toStringAsFixed(1)} · b* ${s.b.toStringAsFixed(1)} · ITA° ${s.ita.toStringAsFixed(0)}',
              style: AppTextStyles.small,
            ),
            if (_at != null)
              Text(
                trf('По фото от {d}', {
                  'd':
                      '${_at!.day.toString().padLeft(2, '0')}.${_at!.month.toString().padLeft(2, '0')}.${_at!.year}',
                }),
                style: AppTextStyles.caption.copyWith(color: pal.subtext),
              ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Text(tr('Покрытие'), style: AppTextStyles.subtitle),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          AppChip(
            label: tr('Любое'),
            selected: _coverage == null,
            onTap: () => setState(() => _coverage = null),
          ),
          for (final e in _coverages.entries)
            AppChip(
              label: tr(e.value),
              selected: _coverage == e.key,
              onTap: () => setState(() => _coverage = e.key),
            ),
        ],
      ),
      const SizedBox(height: 14),
      Text(tr('Финиш'), style: AppTextStyles.subtitle),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          AppChip(
            label: tr('Любой'),
            selected: _finish == null,
            onTap: () => setState(() => _finish = null),
          ),
          for (final e in _finishes.entries)
            AppChip(
              label: tr(e.value),
              selected: _finish == e.key,
              onTap: () => setState(() => _finish = e.key),
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _budget,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _run(),
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        decoration: InputDecoration(labelText: tr('Бюджет (₸)')),
      ),
      const SizedBox(height: 14),
      CustomButton(label: tr('Подобрать тон'), onPressed: _run),
      const SizedBox(height: 16),
      if (_result != null) ..._results(context, _result!),
    ];
  }

  List<Widget> _results(BuildContext context, ShadeMatchResult r) {
    final pal = context.pal;
    final noColour = r.exclusions
        .where((e) => e.reason.contains('не измерен'))
        .length;
    return [
      if (r.matches.isEmpty)
        AppCard(
          key: const Key('shade-empty'),
          child: Text(
            tr(
              'Подходящих оттенков нет: в каталоге пока нет оттенков с измеренным цветом или все отсеяны фильтрами.',
            ),
            style: AppTextStyles.small,
          ),
        ),
      for (final m in r.matches) _card(context, m),
      if (noColour > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            trf('Без измеренного цвета (не сравнивались): {n}', {
              'n': noColour,
            }),
            key: const Key('shade-no-colour-count'),
            style: AppTextStyles.caption.copyWith(color: pal.subtext),
          ),
        ),
      for (final e in r.exclusions.where(
        (e) => !e.reason.contains('не измерен'),
      ))
        Text(
          '${e.candidate.productName} ${e.candidate.shade.code}: ${tr(e.reason)}',
          style: AppTextStyles.caption.copyWith(color: pal.subtext),
        ),
    ];
  }

  Widget _card(BuildContext context, ShadeMatch m) {
    final c = m.candidate;
    final pal = context.pal;
    final lines = <String>[
      tr(ShadeMatcher.closeness(m.deltaE)),
      switch (m.lightness) {
        Lightness.lighter => tr('Светлее вашей кожи'),
        Lightness.darker => tr('Темнее вашей кожи'),
        Lightness.close => tr('Близко по светлоте'),
      },
      switch (m.hueShift) {
        HueShift.pinker => tr('Более розовый оттенок'),
        HueShift.yellower => tr('Более жёлтый оттенок'),
        HueShift.close => tr('Близко по оттенку'),
      },
      if (c.info.coverage != null)
        trf('Покрытие по данным источника: {v}', {
          'v': tr(_coverages[c.info.coverage] ?? c.info.coverage!),
        }),
      if (c.info.finish != null)
        trf('Финиш по данным источника: {v}', {
          'v': tr(_finishes[c.info.finish] ?? c.info.finish!),
        }),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        key: Key('shade-match-${c.productId}-${c.shade.code}'),
        onTap: () => Navigator.pushNamed(
          context,
          AppRoutes.product,
          arguments: c.productId,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${c.productName} · ${c.shade.code}${c.shade.name == null ? '' : ' ${c.shade.name}'}',
              style: AppTextStyles.bodyBold,
            ),
            const SizedBox(height: 4),
            for (final l in lines) Text('• $l', style: AppTextStyles.small),
            Text(
              trf('Почему: разница цвета ΔE00 = {d}', {
                'd': m.deltaE.toStringAsFixed(1),
              }),
              style: AppTextStyles.caption.copyWith(color: pal.subtext),
            ),
            Text(
              m.measured
                  ? tr('Цвет оттенка измерен на образце.')
                  : tr('Цвет оттенка по изображению бренда: приблизительно.'),
              style: AppTextStyles.caption.copyWith(color: AppColors.warning),
            ),
          ],
        ),
      ),
    );
  }
}
