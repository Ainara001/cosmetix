import 'package:cosmetix/database/database_helper.dart';

/// A complexion product and its shades as stored (DB v20).
class ComplexionInfo {
  const ComplexionInfo({
    required this.productId,
    required this.type,
    required this.coverage,
    required this.finish,
    required this.spf,
    required this.sourceUrl,
    required this.checkedAt,
    required this.confidence,
    required this.note,
    required this.shades,
  });

  final int productId;
  final String type;
  final String? coverage;
  final String? finish;
  final String? spf;
  final String sourceUrl;
  final String? checkedAt;
  final String confidence;
  final String? note;
  final List<FoundationShade> shades;

  /// Shades whose colour was measured on a physical sample: the only ones a
  /// colour-matching algorithm may compare as numbers.
  List<FoundationShade> get measured => [
    for (final s in shades)
      if (s.isMeasured) s,
  ];
}

class FoundationShade {
  const FoundationShade({
    required this.code,
    required this.name,
    required this.colour,
    required this.labL,
    required this.labA,
    required this.labB,
    required this.colourStatus,
    required this.colourSource,
    required this.undertone,
    required this.depthLabel,
    required this.sourceUrl,
    required this.confidence,
  });

  final String code;
  final String? name;
  final int? colour;
  final double? labL;
  final double? labA;
  final double? labB;
  final String colourStatus;
  final String? colourSource;
  final String? undertone;
  final String? depthLabel;
  final String sourceUrl;
  final String confidence;

  bool get isMeasured => colourStatus == 'measured_swatch' && labL != null;

  factory FoundationShade.fromMap(Map<String, Object?> m) => FoundationShade(
    code: m['shade_code']! as String,
    name: m['shade_name'] as String?,
    colour: m['colour'] as int?,
    labL: (m['lab_l'] as num?)?.toDouble(),
    labA: (m['lab_a'] as num?)?.toDouble(),
    labB: (m['lab_b'] as num?)?.toDouble(),
    colourStatus: m['colour_status']! as String,
    colourSource: m['colour_source'] as String?,
    undertone: m['undertone'] as String?,
    depthLabel: m['depth_label'] as String?,
    sourceUrl: m['source_url']! as String,
    confidence: m['confidence']! as String,
  );
}

class FoundationShadeRepository {
  const FoundationShadeRepository(this._helper);

  final DatabaseHelper _helper;

  /// Null when the product is not a known complexion product.
  Future<ComplexionInfo?> forProduct(int productId) async {
    final all = await _load(where: 'product_id = ?', args: [productId]);
    return all.isEmpty ? null : all.single;
  }

  Future<List<ComplexionInfo>> all() => _load();

  Future<List<ComplexionInfo>> _load({
    String? where,
    List<Object?>? args,
  }) async {
    final db = await _helper.database;
    final products = await db.query(
      'complexion_products',
      where: where,
      whereArgs: args,
      orderBy: 'product_id',
    );
    final out = <ComplexionInfo>[];
    for (final p in products) {
      final id = p['product_id']! as int;
      final shades = await db.query(
        'foundation_shades',
        where: 'product_id = ?',
        whereArgs: [id],
        orderBy: 'shade_code',
      );
      out.add(
        ComplexionInfo(
          productId: id,
          type: p['type']! as String,
          coverage: p['coverage'] as String?,
          finish: p['finish'] as String?,
          spf: p['spf'] as String?,
          sourceUrl: p['source_url']! as String,
          checkedAt: p['checked_at'] as String?,
          confidence: p['confidence']! as String,
          note: p['note'] as String?,
          shades: [for (final s in shades) FoundationShade.fromMap(s)],
        ),
      );
    }
    return out;
  }
}
