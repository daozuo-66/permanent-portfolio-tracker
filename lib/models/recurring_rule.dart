import '../models/asset_class.dart';

/// 周期记账规则（房租、工资、定投等每月固定项目）
class RecurringRule {
  final String id;
  final String name;
  final TxType type;
  final int amount;
  final String accountId;
  final String? savingVehicleId;
  final String? categoryId;
  final String? peerAccountId;
  final String? peerSavingVehicleId;
  final int dayOfMonth;
  final bool enabled;
  final String? lastRun; // 形如 2026-12，避免同月重复补记

  const RecurringRule({
    required this.id,
    required this.name,
    required this.type,
    required this.amount,
    required this.accountId,
    this.savingVehicleId,
    this.categoryId,
    this.peerAccountId,
    this.peerSavingVehicleId,
    required this.dayOfMonth,
    required this.enabled,
    this.lastRun,
  });

  static RecurringRule fromMap(Map<String, Object?> m) => RecurringRule(
        id: m['id'] as String,
        name: m['name'] as String,
        type: TxType.values.firstWhere((t) => t.code == m['type'],
            orElse: () => TxType.expense),
        amount: (m['amount'] as int?) ?? 0,
        accountId: m['account_id'] as String? ?? '',
        savingVehicleId: m['saving_vehicle_id'] as String?,
        categoryId: m['category_id'] as String?,
        peerAccountId: m['peer_account_id'] as String?,
        peerSavingVehicleId: m['peer_saving_vehicle_id'] as String?,
        dayOfMonth: (m['day_of_month'] as int?) ?? 1,
        enabled: ((m['enabled'] as int?) ?? 1) == 1,
        lastRun: m['last_run'] as String?,
      );
}
