import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The owner's design rule: no gradients and no shadows anywhere in the app
/// (flat, solid colours only).
void main() {
  test('no gradient and no shadow in lib/', () {
    final bad = <String>[];
    final pattern = RegExp(
      r'\b(LinearGradient|RadialGradient|SweepGradient|BoxShadow|Shadow)\s*\(',
    );
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue;
        if (pattern.hasMatch(line)) bad.add('${f.path}:${i + 1}: $line');
      }
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('the theme draws no shadow', () {
    final src = File('lib/core/theme/app_theme.dart').readAsStringSync();
    expect(src, contains('shadow: Colors.transparent'));
    expect(src, contains('shadowColor: Colors.transparent'));
    expect(src, contains('surfaceTint: Colors.transparent'));
    final nonZero = RegExp(r'elevation:\s*[1-9]');
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        expect(nonZero.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
      }
    }
  });
}
