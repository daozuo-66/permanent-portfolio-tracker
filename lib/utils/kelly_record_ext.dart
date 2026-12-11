import '../models/kelly_record.dart';
import 'kelly_calc.dart';

/// 凯利历史记录的筛选条件（全部可空，null 表示不限制该维度）。
class KellyFilter {
  final String? keyword; // 匹配备注 / 参数文本 / 时间
  final double? pMin; // 胜率下限（0–1）
  final double? pMax; // 胜率上限（0–1）
  final double? bMin; // 盈亏比下限
  final double? bMax; // 盈亏比上限

  const KellyFilter({
    this.keyword,
    this.pMin,
    this.pMax,
    this.bMin,
    this.bMax,
  });

  bool get isEmpty =>
      (keyword == null || keyword!.trim().isEmpty) &&
      pMin == null &&
      pMax == null &&
      bMin == null &&
      bMax == null;

  KellyFilter copyWith({
    String? keyword,
    bool clearKeyword = false,
    double? pMin,
    bool clearPMin = false,
    double? pMax,
    bool clearPMax = false,
    double? bMin,
    bool clearBMin = false,
    double? bMax,
    bool clearBMax = false,
  }) {
    return KellyFilter(
      keyword: clearKeyword ? null : (keyword ?? this.keyword),
      pMin: clearPMin ? null : (pMin ?? this.pMin),
      pMax: clearPMax ? null : (pMax ?? this.pMax),
      bMin: clearBMin ? null : (bMin ?? this.bMin),
      bMax: clearBMax ? null : (bMax ?? this.bMax),
    );
  }
}

/// 按 [filter] 过滤历史记录（纯函数，不碰数据库）。
List<KellyRecord> filterKellyRecords(
  List<KellyRecord> list,
  KellyFilter filter,
) {
  if (filter.isEmpty) return list;
  final kw = filter.keyword?.trim().toLowerCase();
  return list.where((r) {
    if (filter.pMin != null && r.p < filter.pMin!) return false;
    if (filter.pMax != null && r.p > filter.pMax!) return false;
    if (filter.bMin != null && r.b < filter.bMin!) return false;
    if (filter.bMax != null && r.b > filter.bMax!) return false;
    if (kw != null && kw.isNotEmpty) {
      final haystack = [
        r.note ?? '',
        'p=${(r.p * 100).toStringAsFixed(1)}',
        'b=${r.b.toStringAsFixed(2)}',
        r.happenedAt.toLocal().toIso8601String(),
      ].join(' ').toLowerCase();
      if (!haystack.contains(kw)) return false;
    }
    return true;
  }).toList();
}

String _csvCell(Object? v) {
  final s = v?.toString() ?? '';
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

String _yuan(int? fen) =>
    fen == null ? '' : (fen / 100).toStringAsFixed(2);

/// 导出为 CSV 文本（含表头）。金额单位：元。
String exportKellyCsv(List<KellyRecord> list) {
  final header = [
    '时间',
    '胜率p',
    '盈亏比b',
    'f*(全)',
    '半凯利',
    '1/3凯利',
    '推荐档',
    '基数(元)',
    '建议金额(元)',
    '备注',
  ];
  final rows = <List<String>>[header];
  for (final r in list) {
    rows.add([
      r.happenedAt.toLocal().toIso8601String().replaceFirst('T', ' '),
      (r.p * 100).toStringAsFixed(2),
      r.b.toStringAsFixed(2),
      r.fFull == null ? '' : (r.fFull! * 100).toStringAsFixed(2),
      r.fHalf == null ? '' : (r.fHalf! * 100).toStringAsFixed(2),
      r.fThird == null ? '' : (r.fThird! * 100).toStringAsFixed(2),
      r.recommended.label,
      _yuan(r.baseAmount),
      _yuan(r.suggestedAmount),
      r.note ?? '',
    ]);
  }
  return rows.map((row) => row.map(_csvCell).join(',')).join('\n');
}

/// 导出为可读纯文本（适合分享/复制）。
String exportKellyText(List<KellyRecord> list) {
  if (list.isEmpty) return '暂无凯利计算历史记录。';
  final buf = StringBuffer('凯利计算历史（共 ${list.length} 条）\n');
  buf.writeln('—' * 24);
  for (var i = 0; i < list.length; i++) {
    final r = list[i];
    final t = r.happenedAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    buf.writeln(
      '${i + 1}. ${two(t.month)}/${two(t.day)} ${two(t.hour)}:${two(t.minute)}  '
      'p=${(r.p * 100).toStringAsFixed(1)}%  b=${r.b.toStringAsFixed(2)}',
    );
    buf.writeln(
      '   全 ${ratioToPercent(r.fFull ?? 0)} · 半 ${ratioToPercent(r.fHalf ?? 0)} · '
      '1/3 ${ratioToPercent(r.fThird ?? 0)} · 推荐 ${r.recommended.label}',
    );
    if (r.baseAmount != null) {
      buf.writeln(
        '   基数 ¥${_yuan(r.baseAmount)} · 建议 ¥${_yuan(r.suggestedAmount)}',
      );
    }
    if (r.note != null && r.note!.trim().isNotEmpty) {
      buf.writeln('   备注：${r.note!.trim()}');
    }
  }
  return buf.toString();
}
