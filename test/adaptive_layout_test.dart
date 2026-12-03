import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/core/layout/adaptive.dart';
import 'package:cosmetix/core/theme/app_theme.dart';

/// Wide screens: pages are shown in a centred column, product grids get more
/// columns; on a phone nothing changes.
void main() {
  test('product columns: 2 on a phone, more on a wide page, at most 4', () {
    expect(Adaptive.productColumns(375), 2);
    expect(Adaptive.productColumns(402), 2);
    expect(Adaptive.productColumns(Adaptive.maxContentWidth), 3);
    expect(Adaptive.productColumns(2000), 4);
  });

  Future<Size> pageSize(WidgetTester t, Size screen) async {
    t.view.physicalSize = screen;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late Size seen;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => AdaptiveFrame(child: child!),
        home: Builder(
          builder: (context) {
            seen = MediaQuery.sizeOf(context);
            return const Scaffold(body: SizedBox.expand(key: Key('page')));
          },
        ),
      ),
    );
    expect(t.takeException(), isNull);
    return seen;
  }

  testWidgets('a phone: the page is the whole screen', (t) async {
    final s = await pageSize(t, const Size(402, 874));
    expect(s.width, 402);
    expect(find.byKey(const Key('adaptive-frame')), findsNothing);
    expect(t.getSize(find.byKey(const Key('page'))).width, 402);
  });

  testWidgets('a laptop: the page is a centred column', (t) async {
    final s = await pageSize(t, const Size(1440, 900));
    expect(s.width, Adaptive.maxContentWidth);
    expect(find.byKey(const Key('adaptive-frame')), findsOneWidget);
    final page = t.getRect(find.byKey(const Key('page')));
    expect(page.width, Adaptive.maxContentWidth);
    expect(page.center.dx, closeTo(720, 1));
  });
}
