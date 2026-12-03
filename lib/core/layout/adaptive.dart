import 'package:flutter/material.dart';

/// Layout for wide screens (tablets, a laptop, an iPad in landscape). The app
/// is designed for a phone: on a wide screen every page is shown in a centred
/// column of [maxContentWidth] instead of being stretched edge to edge, and the
/// product grids get more columns.
class Adaptive {
  Adaptive._();

  /// The widest a page gets (a large phone in landscape is still full width).
  static const maxContentWidth = 760.0;

  /// About how wide a product card wants to be.
  static const productTileWidth = 200.0;

  /// Columns of the product grids for a page [width]: 2 on a phone, up to 4.
  static int productColumns(double width) =>
      (width / productTileWidth).floor().clamp(2, 4);
}

/// Wraps the whole app (`MaterialApp.builder`): below [Adaptive.maxContentWidth]
/// it changes nothing; above it centres the pages in a column of that width and
/// tells them (through [MediaQuery]) that the screen is that wide, so every
/// screen lays itself out as on a large phone.
class AdaptiveFrame extends StatelessWidget {
  const AdaptiveFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width <= Adaptive.maxContentWidth) return child;
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Container(
          key: const Key('adaptive-frame'),
          width: Adaptive.maxContentWidth,
          color: theme.scaffoldBackgroundColor,
          // drawn over the page, so the page keeps the full width
          foregroundDecoration: BoxDecoration(
            border: Border.symmetric(
              vertical: BorderSide(color: theme.dividerColor),
            ),
          ),
          child: MediaQuery(
            data: mq.copyWith(
              size: Size(Adaptive.maxContentWidth, mq.size.height),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
