import 'package:cosmetix/core/i18n/tr.dart';
import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/core/theme/app_text_styles.dart';
import 'package:cosmetix/core/colour/colour_difference.dart';
import 'package:cosmetix/widgets/app_card.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../domain/makeup_look.dart';
import '../engine/tone_compare.dart';
import 'makeup_controls.dart';
import 'makeup_palettes.dart';
import 'virtual_makeup_controller.dart';

/// Up to three tones on the same photo, side by side, with the same intensity
/// and coverage, and how each changes the skin in numbers and words.
class ToneComparePanel extends StatelessWidget {
  const ToneComparePanel({
    super.key,
    required this.controller,
    this.onOpenProduct,
    this.onFavourite,
  });

  final VirtualMakeupController controller;
  final void Function(int productId)? onOpenProduct;
  final void Function(int productId)? onFavourite;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pal = context.pal;
    final f = c.look.foundation;
    final coverage = coverages
        .where((e) => e.$2 == (f.opacity ?? defaultFoundationOpacity))
        .map((e) => tr(e.$1))
        .firstOrNull;
    return Column(
      key: const Key('vm-tone-compare'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Выберите до трёх тонов: они наносятся на это фото одинаково.'),
          style: AppTextStyles.small.copyWith(color: pal.subtext),
        ),
        Text(
          trf('Интенсивность {i}%, покрытие: {c}', {
            'i': (f.intensity * 100).round(),
            'c': coverage ?? '—',
          }),
          style: AppTextStyles.caption.copyWith(color: pal.subtext),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in MakeupPalettes.foundation)
              ActionChip(
                key: Key('vm-tone-add-${s.name}'),
                avatar: CircleAvatar(backgroundColor: s.color, radius: 9),
                label: Text(tr(s.name)),
                onPressed: c.toneOptions.length >= ToneCompare.maxOptions
                    ? null
                    : () =>
                          c.addTone(ToneOption(colour: s.color, label: s.name)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (c.toneOptions.isEmpty)
          Text(
            tr('Пока ничего не выбрано.'),
            style: AppTextStyles.small.copyWith(color: pal.subtext),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < c.toneOptions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _option(context, i)),
              ],
            ],
          ),
        const SizedBox(height: 8),
        Text(
          tr(
            'Цвет на экране приблизительный: он зависит от фото, света и дисплея. Сравнение лица с шеей недоступно: сетка лица не покрывает шею.',
          ),
          style: AppTextStyles.caption.copyWith(color: AppColors.warning),
        ),
      ],
    );
  }

  Widget _option(BuildContext context, int i) {
    final c = controller;
    final o = c.toneOptions[i];
    final img = i < c.toneImages.length ? c.toneImages[i] : null;
    final d = i < c.toneDiffs.length ? c.toneDiffs[i] : null;
    final pal = context.pal;
    return AppCard(
      key: Key('vm-tone-option-$i'),
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: img == null
                ? const Center(child: CircularProgressIndicator())
                : CustomPaint(
                    painter: _FaceCrop(img, _faceRect(c)),
                    child: const SizedBox.expand(),
                  ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              CircleAvatar(backgroundColor: o.colour, radius: 6),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  tr(o.label),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption,
                ),
              ),
              InkWell(
                key: Key('vm-tone-remove-$i'),
                onTap: () => c.removeTone(i),
                child: const Icon(Icons.close, size: 16),
              ),
            ],
          ),
          if (d != null) ...[
            Text(
              'ΔE00 ${d.deltaE.toStringAsFixed(1)}',
              style: AppTextStyles.caption.copyWith(color: pal.subtext),
            ),
            Text(switch (d.lightness) {
              Lightness.lighter => tr('Кожа светлее'),
              Lightness.darker => tr('Кожа темнее'),
              Lightness.close => tr('Светлота почти та же'),
            }, style: AppTextStyles.caption),
            Text(switch (d.hueShift) {
              HueShift.pinker => tr('Розовее'),
              HueShift.yellower => tr('Желтее'),
              HueShift.close => tr('Оттенок почти тот же'),
            }, style: AppTextStyles.caption),
          ],
          if (o.productId != null) ...[
            if (onOpenProduct != null)
              TextButton(
                onPressed: () => onOpenProduct!(o.productId!),
                child: Text(tr('К товару')),
              ),
            if (onFavourite != null)
              TextButton(
                onPressed: () => onFavourite!(o.productId!),
                child: Text(tr('В избранное')),
              ),
          ],
        ],
      ),
    );
  }
}

/// The face part of the photo (the foundation zone with a margin), so the
/// three results are compared on the face, not on the background.
Rect? _faceRect(VirtualMakeupController c) {
  final f = c.face;
  if (f == null) return null;
  final m = f.maskOf(MakeupZone.foundation);
  if (m.isEmpty) return null;
  final pad = 0.12 * m.width;
  return Rect.fromLTWH(
    m.x0 - pad,
    m.y0 - pad,
    m.width + 2 * pad,
    m.height + 2 * pad,
  ).intersect(
    Rect.fromLTWH(0, 0, f.image.width.toDouble(), f.image.height.toDouble()),
  );
}

class _FaceCrop extends CustomPainter {
  _FaceCrop(this.image, this.face);

  final ui.Image image;
  final Rect? face;

  @override
  void paint(Canvas canvas, Size size) {
    var src =
        face ??
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    // keep the box's aspect ratio: widen or heighten the source around its
    // centre instead of stretching the face
    final want = size.width / size.height;
    if (src.width / src.height > want) {
      final h = src.width / want;
      src = Rect.fromCenter(center: src.center, width: src.width, height: h);
    } else {
      final w = src.height * want;
      src = Rect.fromCenter(center: src.center, width: w, height: src.height);
    }
    canvas.drawImageRect(
      image,
      src,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_FaceCrop old) => old.image != image || old.face != face;
}
