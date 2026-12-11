import '../db/app_database.dart';
import '../models/asset_class.dart';
import '../models/daily_snapshot.dart';
import '../utils/date_utils.dart';
import 'balance_repository.dart';

/// 每日资产快照：每日首次启动固化各类金额（Task 7）。
/// 余额由流水聚合派生，快照仅用于首页「较昨日」对比与后续趋势图。
class SnapshotRepository {
  final _balance = BalanceRepository();

  /// 若今日尚无快照则固化一条；幂等，可重复调用。
  Future<void> captureToday() async {
    final db = await AppDatabase.instance.db;
    final dk = DateUtil.dayKey(DateTime.now());
    final existing = await db.rawQuery(
        'SELECT date FROM daily_snapshots WHERE date = ?', [dk]);
    if (existing.isNotEmpty) return;

    final m = await _balance.assetBreakdown();
    final equity = m[AssetClass.equity.code] ?? 0;
    final bond = m[AssetClass.bond.code] ?? 0;
    final cash = m[AssetClass.cash.code] ?? 0;
    final gold = m[AssetClass.gold.code] ?? 0;
    final liability = m[AssetClass.liability.code] ?? 0;
    final investable = await _balance.totalInvestable();
    final totalAssets = equity + bond + cash + gold;

    await db.insert('daily_snapshots', {
      'date': dk,
      'total_assets': totalAssets,
      'equity': equity,
      'bond': bond,
      'cash': cash,
      'gold': gold,
      'liability': liability,
      'investable': investable,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// 最近两条快照（date 倒序）：[0]=今日/最新，[1]=昨日。
  /// 不足两条返回空或单条，首页据此判断是否显示「较昨日」。
  Future<List<DailySnapshot>> lastTwo() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery(
        'SELECT * FROM daily_snapshots ORDER BY date DESC LIMIT 2');
    return rows.map(DailySnapshot.fromMap).toList();
  }

  /// 最近 N 天快照（date 升序），供首页资产趋势迷你图使用。
  Future<List<DailySnapshot>> recent({int limit = 30}) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery(
        'SELECT * FROM daily_snapshots ORDER BY date DESC LIMIT ?', [limit]);
    final list = rows.map(DailySnapshot.fromMap).toList();
    return list.reversed.toList();
  }
}
