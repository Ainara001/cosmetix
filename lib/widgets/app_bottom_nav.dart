import 'package:cosmetix/core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:cosmetix/core/theme/app_colors.dart';
import 'package:cosmetix/providers/cart_provider.dart';
import 'package:cosmetix/providers/nav_provider.dart';
import 'package:cosmetix/routes/app_routes.dart';

/// Bottom navigation shown on the main tabs and on pushed screens.
/// Tapping a tab selects it and returns to the main shell. The raised circle in
/// the middle opens the virtual try-on (the app's main feature); it is not a
/// tab, so the tab numbers stay the same.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({super.key});

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Главная'),
    (Icons.shopping_cart_outlined, Icons.shopping_cart, 'Корзина'),
    (
      Icons.sentiment_satisfied_alt_outlined,
      Icons.sentiment_satisfied_alt,
      'ИИ Чат',
    ),
    (Icons.person_outline, Icons.person, 'Кабинет'),
  ];

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final nav = context.watch<NavProvider>();
    final cartCount = context.select<CartProvider, int>((c) => c.count);

    return Container(
      decoration: BoxDecoration(
        color: pal.surface,
        border: Border(top: BorderSide(color: pal.border)),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          // the items size themselves, so the labels never overflow at any
          // system font size (a fixed height clipped the labels at 2x)
          constraints: const BoxConstraints(minHeight: 62),
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++) ...[
                if (i == 2) const _TryOnButton(),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      context.read<NavProvider>().setTab(i);
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    },
                    child: _NavItem(
                      icon: nav.tab == i ? _items[i].$2 : _items[i].$1,
                      label: tr(_items[i].$3),
                      active: nav.tab == i,
                      badge: i == NavProvider.cart ? cartCount : 0,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.badge,
  });

  final IconData icon;
  final String label;
  final bool active;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final color = active ? context.pal.accent : context.pal.subtext;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Badge(
          isLabelVisible: badge > 0,
          label: Text('$badge'),
          backgroundColor: AppColors.sale,
          child: Icon(icon, color: color, size: 26),
        ),
        const SizedBox(height: 2),
        // five items share the width: at a large system font a label shrinks
        // to fit one line instead of making the bar taller
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

/// The try-on circle in the middle of the bar.
class _TryOnButton extends StatelessWidget {
  const _TryOnButton();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Expanded(
      child: Semantics(
        button: true,
        label: tr('Примерка макияжа'),
        child: InkWell(
          key: const Key('nav-try-on'),
          customBorder: const CircleBorder(),
          onTap: () {
            // already on the try-on: nothing to open again
            if (ModalRoute.of(context)?.settings.name ==
                AppRoutes.virtualMakeup) {
              return;
            }
            Navigator.of(context).pushNamed(AppRoutes.virtualMakeup);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // the circle sticks out above the bar but takes only the room of
              // an ordinary icon, so the bar is not taller than with four tabs
              SizedBox(
                height: 26,
                width: 54,
                child: OverflowBox(
                  maxHeight: 54,
                  maxWidth: 54,
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: pal.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: pal.surface, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: pal.accent.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.face_retouching_natural,
                      color: pal.surface,
                      size: 28,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tr('Примерка'),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11,
                    color: pal.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
