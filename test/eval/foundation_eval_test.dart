import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';

import 'package:cosmetix/core/colour/colour_science.dart';
import 'package:cosmetix/features/virtual_makeup/domain/makeup_look.dart';
import 'package:cosmetix/features/virtual_makeup/engine/color_math.dart'
    show ColorMath;
import 'package:cosmetix/features/virtual_makeup/engine/makeup_backend.dart';
import 'package:cosmetix/features/virtual_makeup/engine/pigment_backend.dart';
import 'package:cosmetix/features/virtual_makeup/engine/polygon_raster.dart';
import 'package:cosmetix/features/virtual_makeup/engine/rgba_image.dart';

import '../virtual_makeup/synthetic_face.dart';

/// Stage 7: the proposed foundation model against a plain alpha blend, on
/// SYNTHETIC faces only (the repository has no real photos with annotations
/// and no measured shade samples). The numbers describe the two algorithms on
/// these pictures; they say nothing about realism on real faces.
///
/// Every number in docs/research/foundation-eval-synthetic.md comes from this
/// file: `EVAL_OUT=docs/research flutter test test/eval/foundation_eval_test.dart`.
void main() {
  const coverage = 0.6;
  const tones = {
    'light': Color(0xFFEFD3BD),
    'beige': Color(0xFFD1A988),
    'deep': Color(0xFF946746),
  };
  // lighting conditions: a per-channel gain on the whole photo (linear light)
  const lights = {
    'neutral': [1.0, 1.0, 1.0],
    'darker': [0.7, 0.7, 0.7],
    'brighter': [1.25, 1.25, 1.25],
    'warm': [1.1, 1.0, 0.85],
    'cool': [0.9, 1.0, 1.12],
  };
  const seeds = [3, 7, 11, 19, 23]; // independent noise patterns

  test('alpha blend vs the pigment model on synthetic faces', () {
    final rows = <Map<String, Object?>>[];
    for (final seed in seeds) {
      final s = SyntheticFace.build(seed: seed);
      for (final le in lights.entries) {
        final photo = _light(s.image, le.value);
        final face = PreparedFace.from(photo, s.points);
        final mask = face.maskOf(MakeupZone.foundation);
        for (final te in tones.entries) {
          for (final method in ['alpha', 'pigment']) {
            final sw = Stopwatch()..start();
            final out = method == 'alpha'
                ? _alpha(photo, mask, te.value, coverage)
                : const PigmentBackend().renderSync(
                    MakeupRequest(
                      face: face,
                      look: MakeupLook(
                        foundation: ZoneLook(
                          color: te.value,
                          intensity: 1,
                          opacity: coverage,
                        ),
                        lips: const ZoneLook(
                          color: Color(0xFF000000),
                          enabled: false,
                        ),
                        eyeshadow: const ZoneLook(
                          color: Color(0xFF000000),
                          enabled: false,
                        ),
                        blush: const ZoneLook(
                          color: Color(0xFF000000),
                          enabled: false,
                        ),
                      ),
                    ),
                  );
            sw.stop();
            // relighting consistency: light(foundation(neutral photo)) vs
            // foundation(light(photo)) — a model that respects the light of
            // the photo gives similar results
            double? relight;
            if (le.key != 'neutral') {
              final neutral = _light(s.image, lights['neutral']!);
              final nface = PreparedFace.from(neutral, s.points);
              final nOut = method == 'alpha'
                  ? _alpha(
                      neutral,
                      nface.maskOf(MakeupZone.foundation),
                      te.value,
                      coverage,
                    )
                  : const PigmentBackend().renderSync(
                      MakeupRequest(
                        face: nface,
                        look: MakeupLook(
                          foundation: ZoneLook(
                            color: te.value,
                            intensity: 1,
                            opacity: coverage,
                          ),
                          lips: const ZoneLook(
                            color: Color(0xFF000000),
                            enabled: false,
                          ),
                          eyeshadow: const ZoneLook(
                            color: Color(0xFF000000),
                            enabled: false,
                          ),
                          blush: const ZoneLook(
                            color: Color(0xFF000000),
                            enabled: false,
                          ),
                        ),
                      ),
                    );
              relight = _meanDeltaE(_light(nOut, le.value), out, mask);
            }
            rows.add({
              'seed': seed,
              'light': le.key,
              'tone': te.key,
              'method': method,
              'texture_ratio':
                  _localContrast(out, mask) / _localContrast(photo, mask),
              'dot_contrast_ratio':
                  _dotContrast(out, s) / _dotContrast(photo, s),
              'skin_change_de00': _meanDeltaE(photo, out, mask),
              'spill_pixels': _spill(photo, out, mask),
              'relight_de00': relight,
              'ms': sw.elapsedMicroseconds / 1000,
            });
          }
        }
      }
    }
    final summary = _summary(rows);
    // ignore: avoid_print
    print(const JsonEncoder.withIndent('  ').convert(summary));
    final dir = Platform.environment['EVAL_OUT'];
    if (dir != null) {
      File('$dir/foundation-eval-synthetic.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'note':
              'Synthetic faces only (test/virtual_makeup/synthetic_face.dart). '
              'Not evidence of realism on real faces.',
          'coverage': coverage,
          'seeds': seeds,
          'lights': lights,
          'tones': {
            for (final e in tones.entries)
              e.key: '#${(e.value.toARGB32() & 0xFFFFFF).toRadixString(16)}',
          },
          'summary': summary,
          'rows': rows,
        }),
      );
    }
    // sanity only: both methods stay inside the mask
    for (final r in rows) {
      expect(r['spill_pixels'], 0);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// Mean and standard deviation of every metric per method.
Map<String, Object?> _summary(List<Map<String, Object?>> rows) {
  final out = <String, Object?>{};
  for (final m in ['alpha', 'pigment']) {
    final r = rows.where((e) => e['method'] == m).toList();
    Map<String, double> stat(String k) {
      final v = [
        for (final e in r)
          if (e[k] != null) (e[k]! as num).toDouble(),
      ];
      final mean = v.reduce((a, b) => a + b) / v.length;
      final sd = math.sqrt(
        v.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b) /
            math.max(1, v.length - 1),
      );
      v.sort();
      return {
        'n': v.length.toDouble(),
        'mean': mean,
        'sd': sd,
        'median': v[v.length ~/ 2],
      };
    }

    out[m] = {
      for (final k in [
        'texture_ratio',
        'dot_contrast_ratio',
        'skin_change_de00',
        'spill_pixels',
        'relight_de00',
        'ms',
      ])
        k: stat(k),
    };
  }
  return out;
}

/// The photo under another light: a gain per channel in linear light.
RgbaImage _light(RgbaImage src, List<double> gain) {
  final out = src.copy();
  for (var i = 0; i < out.width * out.height; i++) {
    for (var c = 0; c < 3; c++) {
      final lin = ColorMath.srgbByteToLinear(src.pixels[i * 4 + c]) * gain[c];
      out.pixels[i * 4 + c] = ColorMath.linearToSrgbByte(lin);
    }
  }
  return out;
}

/// The baseline: a semi-transparent layer of one colour in sRGB.
RgbaImage _alpha(RgbaImage src, MaskPatch m, Color tone, double a) {
  final out = src.copy();
  final t = [
    (tone.r * 255).round(),
    (tone.g * 255).round(),
    (tone.b * 255).round(),
  ];
  for (var py = 0; py < m.height; py++) {
    for (var px = 0; px < m.width; px++) {
      final w = m.data[py * m.width + px] * a;
      if (w <= 0) continue;
      final o = ((m.y0 + py) * src.width + m.x0 + px) * 4;
      for (var c = 0; c < 3; c++) {
        out.pixels[o + c] = ((1 - w) * src.pixels[o + c] + w * t[c]).round();
      }
    }
  }
  return out;
}

Lab _lab(RgbaImage img, int x, int y) {
  final o = (y * img.width + x) * 4;
  return ColourScience.fromRgb(
    img.pixels[o],
    img.pixels[o + 1],
    img.pixels[o + 2],
  );
}

/// Mean over the skin (mask > 0.9) of the standard deviation of L* in 5x5
/// windows: the local contrast (pores, relief, spots).
double _localContrast(RgbaImage img, MaskPatch m) {
  var sum = 0.0, n = 0;
  for (var py = 2; py < m.height - 2; py += 3) {
    for (var px = 2; px < m.width - 2; px += 3) {
      if (m.data[py * m.width + px] < 0.9) continue;
      final ls = <double>[];
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          ls.add(_lab(img, m.x0 + px + dx, m.y0 + py + dy).l);
        }
      }
      final mean = ls.reduce((a, b) => a + b) / ls.length;
      sum += math.sqrt(
        ls.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
            ls.length,
      );
      n++;
    }
  }
  return n == 0 ? 0 : sum / n;
}

/// Mean ΔE00 between each red dot centre and the skin 10 px to its right.
double _dotContrast(RgbaImage img, SyntheticFace s) {
  var sum = 0.0;
  for (final d in s.dots) {
    sum += ColourScience.deltaE2000(
      _lab(img, d.dx.round(), d.dy.round()),
      _lab(img, d.dx.round() + 10, d.dy.round()),
    );
  }
  return sum / s.dots.length;
}

/// Mean ΔE00 between two images over the skin (mask > 0.9).
double _meanDeltaE(RgbaImage a, RgbaImage b, MaskPatch m) {
  var sum = 0.0, n = 0;
  for (var py = 0; py < m.height; py += 4) {
    for (var px = 0; px < m.width; px += 4) {
      if (m.data[py * m.width + px] < 0.9) continue;
      final x = m.x0 + px, y = m.y0 + py;
      sum += ColourScience.deltaE2000(_lab(a, x, y), _lab(b, x, y));
      n++;
    }
  }
  return n == 0 ? 0 : sum / n;
}

/// Pixels changed outside the mask.
int _spill(RgbaImage a, RgbaImage b, MaskPatch m) {
  var n = 0;
  for (var y = 0; y < a.height; y++) {
    for (var x = 0; x < a.width; x++) {
      if (m.at(x, y) > 0) continue;
      final o = (y * a.width + x) * 4;
      if (a.pixels[o] != b.pixels[o] ||
          a.pixels[o + 1] != b.pixels[o + 1] ||
          a.pixels[o + 2] != b.pixels[o + 2]) {
        n++;
      }
    }
  }
  return n;
}
