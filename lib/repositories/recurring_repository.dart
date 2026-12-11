import '../db/app_database.dart';
import '../models/asset_class.dart';
import '../models/recurring_rule.dart';
import 'transaction_repository.dart';

/// 周期记账：规则增删启停 + 到期自动补记（每次启动检查一次）。
class RecurringRepository {
  /// 全部规则（启用在前，按日期排序）
  Future<List<RecurringRule>> all() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('recurring_rules',
        orderBy: 'enabled DESC, day_of_month ASC');
    return rows.map(RecurringRule.fromMap).toList();
  }

  Future<String> add({
    required String name,
    required TxType type,
    required int amount,
    required String accountId,
    String? savingVehicleId,
    String? categoryId,
    String? peerAccountId,
    String? peerSavingVehicleId,
    int dayOfMonth = 1,
  }) async {
    final db = await AppDatabase.instance.db;
    final id = 'rec_${DateTime.now().microsecondsSinceEpoch}';
    await db.insert('recurring_rules', {
      'id': id,
      'name': name,
      'type': type.code,
      'amount': amount,
      'account_id': accountId,
      'saving_vehicle_id': savingVehicleId,
      'category_id': categoryId,
      'peer_account_id': peerAccountId,
      'peer_saving_vehicle_id': peerSavingVehicleId,
      'day_of_month': dayOfMonth,
      'enabled': 1,
      'last_run': null,
      'created_at': DateTime.now().toIso8601String(),
    });
    return id;
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final db = await AppDatabase.instance.db;
    await db.update('recurring_rules', {'enabled': enabled ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> remove(String id) async {
    final db = await AppDatabase.instance.db;
    await db.delete('recurring_rules', where: 'id = ?', whereArgs: [id]);
  }

  /// 检查到期规则并补记流水，返回本次生成的笔数。
  /// 同一个月只补一次；应用长时间未打开时只补当月，不批量补历史。
  Future<int> runDue(DateTime now) async {
    final rules = await all();
    final monthKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final db = await AppDatabase.instance.db;
    final txRepo = TransactionRepository();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    var count = 0;
    for (final r in rules) {
      if (!r.enabled) continue;
      if (r.lastRun == monthKey) continue;
      if (now.day < r.dayOfMonth) continue;
      final day = r.dayOfMonth > daysInMonth ? daysInMonth : r.dayOfMonth;
      await txRepo.insert(
        type: r.type,
        amount: r.amount,
        accountId: r.accountId,
        savingVehicleId: r.savingVehicleId,
        categoryId: r.categoryId,
        peerAccountId: r.type == TxType.transfer || r.type == TxType.invest
            ? r.peerAccountId
            : null,
        peerSavingVehicleId:
            r.type == TxType.transfer || r.type == TxType.invest
                ? r.peerSavingVehicleId
                : null,
        happenedAt: DateTime(now.year, now.month, day),
        note: '${r.name}（周期记账）',
        source: 'recurring',
      );
      await db.update('recurring_rules', {'last_run': monthKey},
          where: 'id = ?', whereArgs: [r.id]);
      count++;
    }
    return count;
  }
}
