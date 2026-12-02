import 'dart:convert';

import 'package:cosmetix/database/catalog_data.dart';
import 'package:cosmetix/database/catalog_structure_data.dart';

/// The kinds of complexion products the shade catalog knows.
abstract final class ComplexionType {
  static const foundation = 'foundation';
  static const cushion = 'cushion';
  static const bb = 'bb';
  static const cc = 'cc';
  static const concealer = 'concealer';

  static const all = {foundation, cushion, bb, cc, concealer};
}

/// Where the colour of a shade comes from. `measured_swatch` is the only
/// status a shade-matching algorithm may treat as a real measurement; a
/// manufacturer swatch is an image the brand published (colour-managed by
/// nobody); `missing` means there is no colour at all.
abstract final class ShadeColourStatus {
  static const missing = 'missing';
  static const manufacturerSwatch = 'manufacturer_swatch';
  static const measuredSwatch = 'measured_swatch';

  static const all = {missing, manufacturerSwatch, measuredSwatch};
}

abstract final class ShadeUndertone {
  static const all = {'cool', 'neutral', 'warm', 'olive'};
}

abstract final class ShadeCoverage {
  static const all = {'sheer', 'light', 'medium', 'full'};
}

abstract final class ShadeFinish {
  static const all = {'matte', 'natural', 'radiant'};
}

/// One shade of a complexion product, as a source states it. Every field a
/// source does not support is null, never guessed. The colour of the package
/// or of a product photo is NOT a shade colour.
class FoundationShadeSeed {
  const FoundationShadeSeed({
    required this.code,
    required this.name,
    required this.colourStatus,
    this.rgb,
    this.labL,
    this.labA,
    this.labB,
    this.colourSource,
    this.measurementRef,
    this.undertone,
    this.undertoneSource,
    this.depthLabel,
    required this.sourceUrl,
    required this.checkedAt,
    required this.confidence,
    this.note,
  });

  final String code;
  final String? name;
  final String colourStatus;

  /// 0xAARRGGBB (opaque).
  final int? rgb;
  final double? labL;
  final double? labA;
  final double? labB;
  final String? colourSource;
  final String? measurementRef;

  /// What the manufacturer calls it (W, N, C ...), with its source.
  final String? undertone;
  final String? undertoneSource;

  /// The manufacturer's own depth words ("Light", "Medium").
  final String? depthLabel;
  final String sourceUrl;
  final String? checkedAt;
  final String confidence;
  final String? note;

  bool get hasLab => labL != null;

  factory FoundationShadeSeed.fromJson(String product, Map<String, Object?> j) {
    String where(String k) =>
        'foundation_shades.json: $product ${j['code']}: $k';
    T? opt<T>(String k) {
      final v = j[k];
      if (v == null) return null;
      if (v is T) return v as T;
      throw FormatException(where('"$k" has the wrong type'));
    }

    final code = opt<String>('code');
    if (code == null || code.trim().isEmpty) {
      throw FormatException(where('"code" is required'));
    }
    final status = opt<String>('colour_status') ?? ShadeColourStatus.missing;
    if (!ShadeColourStatus.all.contains(status)) {
      throw FormatException(where('unknown colour_status "$status"'));
    }
    final rgbText = opt<String>('rgb');
    int? rgb;
    if (rgbText != null) {
      final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(rgbText);
      if (m == null) throw FormatException(where('"rgb" must be #RRGGBB'));
      rgb = 0xFF000000 | int.parse(m[1]!, radix: 16);
    }
    final lab = opt<List>('lab');
    double? l, a, b;
    if (lab != null) {
      if (lab.length != 3 || lab.any((e) => e is! num)) {
        throw FormatException(where('"lab" must be [L, a, b]'));
      }
      l = (lab[0] as num).toDouble();
      a = (lab[1] as num).toDouble();
      b = (lab[2] as num).toDouble();
      if (l < 0 || l > 100 || a.abs() > 128 || b.abs() > 128) {
        throw FormatException(where('"lab" is out of range'));
      }
    }
    final colourSource = opt<String>('colour_source');
    final hasColour = rgb != null || l != null;
    if (hasColour == (status == ShadeColourStatus.missing)) {
      throw FormatException(
        where('a colour needs a colour_status other than "missing", and back'),
      );
    }
    if (hasColour && (colourSource == null || colourSource.isEmpty)) {
      throw FormatException(where('a colour without "colour_source"'));
    }
    final ref = opt<String>('measurement_ref');
    if (status == ShadeColourStatus.measuredSwatch &&
        (ref == null || l == null)) {
      throw FormatException(
        where('a measured swatch needs "lab" and "measurement_ref"'),
      );
    }
    final undertone = opt<String>('undertone');
    if (undertone != null && !ShadeUndertone.all.contains(undertone)) {
      throw FormatException(where('unknown undertone "$undertone"'));
    }
    final undertoneSource = opt<String>('undertone_source');
    if (undertone != null && undertoneSource == null) {
      throw FormatException(where('an undertone without "undertone_source"'));
    }
    final source = opt<String>('source_url');
    if (source == null || !source.startsWith('https://')) {
      throw FormatException(where('"source_url" must be an https address'));
    }
    final confidence = opt<String>('confidence');
    if (confidence == null || !FactConfidence.all.contains(confidence)) {
      throw FormatException(where('unknown confidence "$confidence"'));
    }
    return FoundationShadeSeed(
      code: code.trim(),
      name: opt<String>('name'),
      colourStatus: status,
      rgb: rgb,
      labL: l,
      labA: a,
      labB: b,
      colourSource: colourSource,
      measurementRef: ref,
      undertone: undertone,
      undertoneSource: undertoneSource,
      depthLabel: opt<String>('depth_label'),
      sourceUrl: source,
      checkedAt: opt<String>('checked_at'),
      confidence: confidence,
      note: opt<String>('note'),
    );
  }
}

/// A complexion product of the catalog and what is known about its range.
class FoundationProductSeed {
  const FoundationProductSeed({
    required this.productKey,
    required this.type,
    this.coverage,
    this.finish,
    this.spf,
    required this.sourceUrl,
    required this.checkedAt,
    required this.confidence,
    this.note,
    required this.shades,
  });

  final String productKey;
  final String type;
  final String? coverage;
  final String? finish;
  final String? spf;
  final String sourceUrl;
  final String? checkedAt;
  final String confidence;
  final String? note;
  final List<FoundationShadeSeed> shades;

  factory FoundationProductSeed.fromJson(Map<String, Object?> j) {
    final key = j['product'];
    if (key is! String || !key.contains('|')) {
      throw const FormatException(
        'foundation_shades.json: "product" must be "Brand|Name"',
      );
    }
    String where(String k) => 'foundation_shades.json: $key: $k';
    final type = j['type'];
    if (type is! String || !ComplexionType.all.contains(type)) {
      throw FormatException(where('unknown type "$type"'));
    }
    final coverage = j['coverage'];
    if (coverage != null && !ShadeCoverage.all.contains(coverage)) {
      throw FormatException(where('unknown coverage "$coverage"'));
    }
    final finish = j['finish'];
    if (finish != null && !ShadeFinish.all.contains(finish)) {
      throw FormatException(where('unknown finish "$finish"'));
    }
    final source = j['source_url'];
    if (source is! String || !source.startsWith('https://')) {
      throw FormatException(where('"source_url" must be an https address'));
    }
    final confidence = j['confidence'];
    if (confidence is! String || !FactConfidence.all.contains(confidence)) {
      throw FormatException(where('unknown confidence "$confidence"'));
    }
    final shades = [
      for (final s in (j['shades'] as List? ?? const []))
        FoundationShadeSeed.fromJson(key, (s as Map).cast()),
    ];
    final codes = <String>{};
    for (final s in shades) {
      if (!codes.add(s.code)) {
        throw FormatException(where('shade ${s.code} is listed twice'));
      }
    }
    return FoundationProductSeed(
      productKey: key,
      type: type,
      coverage: coverage as String?,
      finish: finish as String?,
      spf: j['spf'] as String?,
      sourceUrl: source,
      checkedAt: j['checked_at'] as String?,
      confidence: confidence,
      note: j['note'] as String?,
      shades: shades,
    );
  }
}

/// `assets/catalog/foundation_shades.json`.
class FoundationShadeData {
  FoundationShadeData(this.products) {
    final keys = <String>{};
    for (final p in products) {
      if (!keys.add(p.productKey)) {
        throw FormatException(
          'foundation_shades.json: ${p.productKey} is listed twice',
        );
      }
    }
  }

  static const asset = 'assets/catalog/foundation_shades.json';

  final List<FoundationProductSeed> products;

  factory FoundationShadeData.parse(String json) {
    final j = jsonDecode(json);
    if (j is! Map || j['products'] is! List) {
      throw const FormatException('foundation_shades.json: needs "products"');
    }
    return FoundationShadeData([
      for (final e in j['products'] as List)
        FoundationProductSeed.fromJson((e as Map).cast()),
    ]);
  }

  void validateAgainst(CatalogData catalog) {
    final byKey = catalog.byKey;
    for (final p in products) {
      if (!byKey.containsKey(p.productKey)) {
        throw FormatException(
          'foundation_shades.json: no catalog product ${p.productKey}',
        );
      }
    }
  }

  static FoundationShadeData? _cache;

  static Future<FoundationShadeData> load([
    Future<String> Function(String path)? reader,
  ]) async {
    if (reader == null && _cache != null) return _cache!;
    final read = reader ?? CatalogData.assetReader;
    final data = FoundationShadeData.parse(await read(asset));
    if (reader == null) _cache = data;
    return data;
  }
}
