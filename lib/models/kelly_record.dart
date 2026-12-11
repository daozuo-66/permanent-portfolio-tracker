import '../utils/kelly_calc.dart';

/// 凯利计算历史记录（PRD 3.4 #7）：本地保存最近计算，可快速复用参数。
///
/// 表结构见 [AppDatabase] 中 `kelly_records`（schema v2 已含，无需迁移）。
class KellyRecord {
  final String id;
  final double p; // 胜率 0–1
  final double b; // 盈亏比 > 0
  final double? fFull;
  final double? fHalf;
  final double? fThird;
  final KellyTier recommended;
  final int? baseAmount; // 当时可投资金额（分）
  final int? suggestedAmount; // 推荐档建议投入金额（分）
  final String? note;
  final DateTime happenedAt;

  const KellyRecord({
    required this.id,
    required this.p,
    required this.b,
    required this.fFull,
    required this.fHalf,
    required this.fThird,
    required this.recommended,
    required this.baseAmount,
    required this.suggestedAmount,
    required this.happenedAt,
    this.note,
  });

  factory KellyRecord.fromMap(Map<String, dynamic> m) => KellyRecord(
        id: m['id'] as String,
        p: (m['p'] as num).toDouble(),
        b: (m['b'] as num).toDouble(),
        fFull: (m['f_full'] as num?)?.toDouble(),
        fHalf: (m['f_half'] as num?)?.toDouble(),
        fThird: (m['f_third'] as num?)?.toDouble(),
        recommended: KellyTier.values.byName(m['recommended'] as String),
        baseAmount: m['base_amount'] as int?,
        suggestedAmount: m['suggested_amount'] as int?,
        note: m['note'] as String?,
        happenedAt: DateTime.parse(m['happened_at'] as String),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'p': p,
        'b': b,
        'f_full': fFull,
        'f_half': fHalf,
        'f_third': fThird,
        'recommended': recommended.name,
        'base_amount': baseAmount,
        'suggested_amount': suggestedAmount,
        'note': note,
        'happened_at': happenedAt.toIso8601String(),
      };
}
