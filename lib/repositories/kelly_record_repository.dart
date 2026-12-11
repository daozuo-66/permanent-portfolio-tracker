import '../db/app_database.dart';
import '../models/kelly_record.dart';
import '../utils/kelly_calc.dart';

/// 凯利计算历史：保存最近计算，可快速复用参数（PRD 3.4 #7）。
class KellyRecordRepository {
  static int _seq = 0;
  static String _genId() =>
      'kr_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  /// 最多保留的历史条数（超出后按时间倒序裁剪）
  static const maxKeep = 50;

  /// 保存一次计算到历史。返回新记录 id。
  ///
  /// [baseAmount] 为当时的可投资金额（分）；[recommended] 取用户设置的默认档位，
  /// 其对应金额存入 [KellyRecord.suggestedAmount]。
  Future<String> insert({
    required double p,
    required double b,
    required KellyResult result,
    required KellyTier recommended,
    int? baseAmount,
    String? note,
  }) async {
    final db = await AppDatabase.instance.db;
    final id = _genId();
    final suggested = result.tiers
        .firstWhere((t) => t.tier == recommended,
            orElse: () => result.tiers.first)
        .amountFen;
    final rec = KellyRecord(
      id: id,
      p: p,
      b: b,
      fFull: result.full.ratio,
      fHalf: result.half.ratio,
      fThird: result.third.ratio,
      recommended: recommended,
      baseAmount: baseAmount,
      suggestedAmount: suggested,
      note: note,
      happenedAt: DateTime.now(),
    );
    await db.insert('kelly_records', rec.toMap());
    // 裁剪：仅保留最近 maxKeep 条，避免无限增长
    await db.rawDelete(
      'DELETE FROM kelly_records WHERE id NOT IN '
      '(SELECT id FROM kelly_records ORDER BY happened_at DESC LIMIT ?)',
      [maxKeep],
    );
    return id;
  }

  /// 最近 [limit] 条，按 happened_at 倒序。
  Future<List<KellyRecord>> recent({int limit = 20}) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery(
      'SELECT * FROM kelly_records ORDER BY happened_at DESC LIMIT ?',
      [limit],
    );
    return rows.map(KellyRecord.fromMap).toList();
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.db;
    await db.delete('kelly_records', where: 'id = ?', whereArgs: [id]);
  }

  /// 清空全部历史记录。
  Future<void> clearAll() async {
    final db = await AppDatabase.instance.db;
    await db.delete('kelly_records');
  }

  /// 更新一条记录的备注（传 null 即清除备注）。
  Future<void> updateNote(String id, String? note) async {
    final db = await AppDatabase.instance.db;
    await db.update(
      'kelly_records',
      {'note': note},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 全部记录（按时间倒序），导出用。
  Future<List<KellyRecord>> all() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery(
      'SELECT * FROM kelly_records ORDER BY happened_at DESC',
    );
    return rows.map(KellyRecord.fromMap).toList();
  }
}
