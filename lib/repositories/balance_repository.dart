import '../db/app_database.dart';
import '../models/account.dart';
import '../models/asset_class.dart';
import '../models/saving_vehicle.dart';

/// 余额与资产聚合查询：余额由流水聚合派生（视图），不存可变余额字段。
class BalanceRepository {
  Future<List<Account>> accountsWithBalance() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery('''
      SELECT a.*, v.balance AS balance
      FROM accounts a
      LEFT JOIN v_account_balance v ON v.account_id = a.id
      ORDER BY a.is_archived, a.sort_order
    ''');
    return rows.map(Account.fromMap).toList();
  }

  Future<List<SavingVehicle>> savingVehiclesWithBalance(String accountId) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery('''
      SELECT sv.*, vs.balance AS balance
      FROM saving_vehicles sv
      LEFT JOIN v_saving_balance vs ON vs.saving_vehicle_id = sv.id
      WHERE sv.account_id = ?
      ORDER BY sv.is_archived, sv.is_default DESC, sv.is_preset DESC, sv.name
    ''', [accountId]);
    return rows.map(SavingVehicle.fromMap).toList();
  }

  /// 各类资产金额聚合（含 liability），来自 v_saving_balance。
  Future<Map<String, int>> assetBreakdown() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery('''
      SELECT asset_class, COALESCE(SUM(balance), 0) AS amount
      FROM v_saving_balance
      WHERE is_archived = 0
      GROUP BY asset_class
    ''');
    final map = <String, int>{};
    for (final r in rows) {
      map[r['asset_class'] as String] = (r['amount'] as int?) ?? 0;
    }
    return map;
  }

  /// 仅可投资金融资产：四类中 investable=1 的金额之和
  Future<int> totalInvestable() async {
    final db = await AppDatabase.instance.db;
    final r = await db.rawQuery('''
      SELECT COALESCE(SUM(balance), 0) AS amount
      FROM v_saving_balance
      WHERE is_archived = 0 AND investable = 1
        AND asset_class IN ('equity','bond','cash','gold')
    ''');
    return (r.first['amount'] as int?) ?? 0;
  }

  /// 净资产 = 四类资产之和 − 负债
  Future<int> netAsset() async {
    final m = await assetBreakdown();
    final assets = (m[AssetClass.equity.code] ?? 0) +
        (m[AssetClass.bond.code] ?? 0) +
        (m[AssetClass.cash.code] ?? 0) +
        (m[AssetClass.gold.code] ?? 0);
    return assets - (m[AssetClass.liability.code] ?? 0);
  }

  /// 按基数返回四类资产金额（环形图占比用）。
  /// investable: 仅 investable=1；netAsset: 四类全部（负债不在环形图中）。
  Future<Map<String, int>> breakdownByBase(BaseType base) async {
    final db = await AppDatabase.instance.db;
    final filter = base == BaseType.investable ? 'AND investable = 1' : '';
    final rows = await db.rawQuery('''
      SELECT asset_class, COALESCE(SUM(balance), 0) AS amount
      FROM v_saving_balance
      WHERE is_archived = 0
        AND asset_class IN ('equity','bond','cash','gold')
        $filter
      GROUP BY asset_class
    ''');
    final map = <String, int>{
      for (final c in AssetClass.four) c.code: 0,
    };
    for (final r in rows) {
      map[r['asset_class'] as String] = (r['amount'] as int?) ?? 0;
    }
    return map;
  }

  /// 按基数返回总额
  Future<int> totalByBase(BaseType base) async =>
      base == BaseType.investable ? totalInvestable() : netAsset();

  /// 每个资产类别选一个代表性储蓄方式（优先有余额的），供调仓「一键同步」
  /// 映射到具体账户/储蓄方式。返回 code -> 储蓄方式（含 balance 运行时字段）。
  Future<Map<String, SavingVehicle>> representativeVehicles() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery('''
      SELECT sv.*, COALESCE(vs.balance, 0) AS balance
      FROM saving_vehicles sv
      LEFT JOIN v_saving_balance vs ON vs.saving_vehicle_id = sv.id
      WHERE sv.is_archived = 0
      ORDER BY sv.asset_class, sv.investable DESC, vs.balance DESC, sv.is_default DESC, sv.name
    ''');
    final map = <String, SavingVehicle>{};
    for (final r in rows) {
      final code = r['asset_class'] as String;
      map.putIfAbsent(code, () => SavingVehicle.fromMap(r));
    }
    return map;
  }
}
