import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/account.dart';
import '../models/app_transaction.dart';
import '../models/asset_class.dart';
import '../models/category.dart';
import '../models/daily_snapshot.dart';
import '../models/kelly_record.dart';
import '../models/rebalance_execution.dart';
import '../models/recurring_rule.dart';
import '../models/saving_vehicle.dart';
import '../repositories/account_repository.dart';
import '../repositories/backup_repository.dart';
import '../repositories/balance_repository.dart';
import '../repositories/budget_repository.dart';
import '../repositories/kelly_record_repository.dart';
import '../repositories/rebalance_repository.dart';
import '../repositories/recurring_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/snapshot_repository.dart';
import '../repositories/transaction_repository.dart';
import '../utils/kelly_calc.dart';
import '../utils/kelly_record_ext.dart';
import '../utils/rebalance_calc.dart';
import '../utils/tx_display.dart';

/* ---------- Repository 单例 ---------- */

final balanceRepoProvider = Provider((ref) => BalanceRepository());
final accountRepoProvider = Provider((ref) => AccountRepository());
final txRepoProvider = Provider((ref) => TransactionRepository());
final settingsRepoProvider = Provider((ref) => SettingsRepository());
final snapshotRepoProvider = Provider((ref) => SnapshotRepository());
final backupRepoProvider = Provider((ref) => BackupRepository());
final rebalanceRepoProvider = Provider((ref) => RebalanceRepository());
final recurringRepoProvider = Provider((ref) => RecurringRepository());
final budgetRepoProvider = Provider((ref) => BudgetRepository());

/// 周期记账规则列表
final recurringRulesProvider = FutureProvider<List<RecurringRule>>(
    (ref) => ref.watch(recurringRepoProvider).all());

/// 分类月度预算（categoryId → 金额）
final budgetsProvider = FutureProvider<Map<String, int>>(
    (ref) => ref.watch(budgetRepoProvider).all());

/// 最近调仓执行记录
final rebalanceHistoryProvider = FutureProvider<List<RebalanceExecution>>(
    (ref) => ref.watch(rebalanceRepoProvider).recent(limit: 10));
final kellyRecordRepoProvider = Provider((ref) => KellyRecordRepository());

/* ---------- 数据查询（记账后 invalidate 刷新） ---------- */

final accountsProvider =
    FutureProvider<List<Account>>((ref) => ref.watch(accountRepoProvider).accounts());

/// 账户列表（含运行时余额，用于账户管理页展示）
final accountsWithBalanceProvider = FutureProvider<List<Account>>(
    (ref) => ref.watch(balanceRepoProvider).accountsWithBalance());

/// 某账户下的储蓄方式（含运行时余额，含已归档，UI 内区分展示）
final savingVehiclesWithBalanceProvider =
    FutureProvider.family<List<SavingVehicle>, String>((ref, accountId) =>
        ref.watch(balanceRepoProvider).savingVehiclesWithBalance(accountId));

/// 每类资产的代表性储蓄方式（调仓「一键同步」映射账户用）
final representativeVehiclesProvider =
    FutureProvider<Map<String, SavingVehicle>>(
        (ref) => ref.watch(balanceRepoProvider).representativeVehicles());

final assetBreakdownProvider =
    FutureProvider<Map<String, int>>((ref) => ref.watch(balanceRepoProvider).assetBreakdown());

final recentTxProvider = FutureProvider<List<AppTransaction>>((ref) async {
  // 多取 6 行再合并双边交易，保证首页凑满 3 条逻辑记录
  final rows = await ref.watch(txRepoProvider).recent(limit: 6);
  final merged = TxDisplay.mergeLogicalRows(rows);
  return merged.take(3).toList();
});

/// 某账户的全部流水（倒序），账户明细页用
final accountTxsProvider =
    FutureProvider.family<List<AppTransaction>, String>(
        (ref, accountId) => ref.watch(txRepoProvider).byAccount(accountId));

/// 全部收支分类（列表展示分类名 / 筛选用）
final allCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  final repo = ref.watch(accountRepoProvider);
  final expense = await repo.categories(TxType.expense);
  final income = await repo.categories(TxType.income);
  return [...expense, ...income];
});

/// 按当前基数的四类资产金额（环形图用）
final breakdownByBaseProvider = FutureProvider<Map<String, int>>((ref) async {
  final base = ref.watch(baseTypeProvider);
  return ref.watch(balanceRepoProvider).breakdownByBase(base);
});

/// 按当前基数的资产总额
final totalByBaseProvider = FutureProvider<int>((ref) async {
  final base = ref.watch(baseTypeProvider);
  return ref.watch(balanceRepoProvider).totalByBase(base);
});

/// 仅可投资金融资产总额（凯利仓位金额换算的固定基数，不随用户切换的基数变）
final investableTotalProvider = FutureProvider<int>(
    (ref) => ref.watch(balanceRepoProvider).totalInvestable());

/// 净资产总额（用于判定「净资产 ≤ 0」边界：凯利金额换算禁用）
final netAssetProvider =
    FutureProvider<int>((ref) => ref.watch(balanceRepoProvider).netAsset());

/// 凯利计算历史（最近 20 条）。保存/删除后 invalidate 刷新。
final kellyRecordsProvider = FutureProvider<List<KellyRecord>>(
    (ref) => ref.watch(kellyRecordRepoProvider).recent(limit: 20));

/// 历史记录筛选条件（关键词 + 胜率/盈亏比范围）。
final kellyFilterProvider =
    NotifierProvider<KellyFilterNotifier, KellyFilter>(
        KellyFilterNotifier.new);

class KellyFilterNotifier extends Notifier<KellyFilter> {
  @override
  KellyFilter build() => const KellyFilter();

  void set(KellyFilter f) => state = f;
  void reset() => state = const KellyFilter();
}

/// 应用了筛选条件的历史记录（纯函数过滤，保存/删除/清空后随 kellyRecordsProvider 自动刷新）。
final filteredKellyRecordsProvider =
    FutureProvider<List<KellyRecord>>((ref) async {
  final all = await ref.watch(kellyRecordsProvider.future);
  final filter = ref.watch(kellyFilterProvider);
  return filterKellyRecords(all, filter);
});

/// 调仓方案：组合当前基数四类金额 + 目标占比 + 偏离阈值（纯函数计算）。
/// 记账后随 breakdownByBaseProvider 一起 invalidate 刷新。
final rebalanceProvider = FutureProvider<RebalanceResult>((ref) async {
  final current = await ref.watch(breakdownByBaseProvider.future);
  final targets = ref.watch(targetRatiosProvider);
  final threshold = ref.watch(driftThresholdProvider);
  final targetMap = {
    for (var i = 0; i < AssetClass.four.length; i++)
      AssetClass.four[i].code: targets[i],
  };
  return computeRebalance(current, targetMap, threshold);
});

/// 某月流水（monthKey = YYYY-MM），记账后 invalidate 刷新
final monthTxProvider =
    FutureProvider.family<List<AppTransaction>, String>((ref, monthKey) {
  final parts = monthKey.split('-');
  final month = DateTime(int.parse(parts[0]), int.parse(parts[1]));
  return ref.watch(txRepoProvider).byMonth(month);
});

/// 某月每日收支聚合（仅 expense/income），key 为 dayKey
final dailyAggProvider = FutureProvider.family<Map<String, Map<String, int>>,
    String>((ref, monthKey) {
  final parts = monthKey.split('-');
  final month = DateTime(int.parse(parts[0]), int.parse(parts[1]));
  return ref.watch(txRepoProvider).dailyAggregation(month);
});

/// 较昨日资产差值（分），按当前基数。null = 暂无昨日快照可对比。
/// 较昨日资产差值（分）与昨日基数金额。null = 暂无昨日快照可对比。
final snapshotDiffProvider =
    FutureProvider<({int diff, int prev})?>((ref) async {
  final base = ref.watch(baseTypeProvider);
  final list = await ref.watch(snapshotRepoProvider).lastTwo();
  if (list.length < 2) return null;
  int value(DailySnapshot s) => base == BaseType.investable
      ? s.investable
      : (s.totalAssets - s.liability);
  final today = value(list[0]);
  final prev = value(list[1]);
  return (diff: today - prev, prev: prev);
});

/// 最近 30 天资产快照走势（按当前基数，单位分，时间升序）
final snapshotTrendProvider = FutureProvider<List<int>>((ref) async {
  final base = ref.watch(baseTypeProvider);
  final list = await ref.watch(snapshotRepoProvider).recent(limit: 30);
  return list
      .map((s) => base == BaseType.investable
          ? s.investable
          : s.totalAssets - s.liability)
      .toList();
});

/* ---------- 首页基数（持久化） ---------- */

final baseTypeProvider =
    NotifierProvider<BaseTypeNotifier, BaseType>(BaseTypeNotifier.new);

class BaseTypeNotifier extends Notifier<BaseType> {
  static const _key = 'base_type';
  @override
  BaseType build() => BaseType.investable;

  Future<void> load() async {
    final v = await ref.read(settingsRepoProvider).getString(_key);
    if (v != null) state = BaseType.fromCode(v);
  }

  Future<void> set(BaseType b) async {
    state = b;
    await ref.read(settingsRepoProvider).setString(_key, b.code);
  }
}

/* ---------- 记账页视图模式（持久化） ---------- */

enum AccountingView { list, calendar }

final accountingViewProvider =
    NotifierProvider<AccountingViewNotifier, AccountingView>(
        AccountingViewNotifier.new);

class AccountingViewNotifier extends Notifier<AccountingView> {
  static const _key = 'accounting_view';
  @override
  AccountingView build() => AccountingView.calendar; // 方案：默认日历视图

  Future<void> load() async {
    final v = await ref.read(settingsRepoProvider).getString(_key);
    if (v == 'list') state = AccountingView.list;
    if (v == 'calendar') state = AccountingView.calendar;
  }

  Future<void> set(AccountingView v) async {
    state = v;
    await ref.read(settingsRepoProvider).setString(_key, v.name);
  }
}

/* ---------- 资产配置：目标占比（持久化） ---------- */

final targetRatiosProvider =
    NotifierProvider<TargetRatiosNotifier, List<double>>(
        TargetRatiosNotifier.new);

class TargetRatiosNotifier extends Notifier<List<double>> {
  @override
  List<double> build() => List.of(SettingsRepository.defaultTargetRatios);

  Future<void> load() async {
    state = await ref.read(settingsRepoProvider).getTargetRatios();
  }

  /// 校验通过后写入：长度 4、每项 ≥ 0、和 = 100（容差 0.01）。
  /// 返回 null 表示成功；返回错误文案表示校验失败。
  Future<String?> set(List<double> ratios) async {
    if (ratios.length != 4) return '需填写四项';
    if (ratios.any((r) => r < 0)) return '占比不能为负';
    final sum = ratios.reduce((a, b) => a + b);
    if ((sum - 100).abs() > 0.01) return '四项之和须等于 100%（当前 ${sum.toStringAsFixed(2)}%）';
    state = List.of(ratios);
    await ref.read(settingsRepoProvider).setTargetRatios(ratios);
    return null;
  }
}

/* ---------- 资产配置：偏离阈值（持久化） ---------- */

final driftThresholdProvider =
    NotifierProvider<DriftThresholdNotifier, double>(DriftThresholdNotifier.new);

class DriftThresholdNotifier extends Notifier<double> {
  @override
  double build() => SettingsRepository.defaultDriftThreshold;

  Future<void> load() async {
    state = await ref.read(settingsRepoProvider).getDriftThreshold();
  }

  /// 校验通过后写入：0 ≤ t ≤ 20。返回 null 成功，否则错误文案。
  Future<String?> set(double t) async {
    if (t < 0 || t > 20) return '阈值须在 0% – 20% 之间';
    state = t;
    await ref.read(settingsRepoProvider).setDriftThreshold(t);
    return null;
  }
}

/* ---------- 凯利：默认推荐档位（持久化） ---------- */

final kellyDefaultTierProvider =
    NotifierProvider<KellyDefaultTierNotifier, KellyTier>(
        KellyDefaultTierNotifier.new);

class KellyDefaultTierNotifier extends Notifier<KellyTier> {
  @override
  KellyTier build() => SettingsRepository.defaultKellyTier;

  Future<void> load() async {
    state = await ref.read(settingsRepoProvider).getKellyDefaultTier();
  }

  Future<void> set(KellyTier tier) async {
    state = tier;
    await ref.read(settingsRepoProvider).setKellyDefaultTier(tier);
  }
}

/// 全部储蓄方式（含所属账户，列表筛选用）
final allSavingVehiclesProvider =
    FutureProvider<List<SavingVehicle>>((ref) async {
  final accounts = await ref.watch(accountsWithBalanceProvider.future);
  final repo = ref.watch(balanceRepoProvider);
  final out = <SavingVehicle>[];
  for (final a in accounts.where((a) => !a.isArchived)) {
    out.addAll(await repo.savingVehiclesWithBalance(a.id));
  }
  return out.where((s) => !s.isArchived).toList();
});

/* ---------- 记账列表：月份与筛选 ---------- */

/// 列表视图当前查看的月份（归一到 1 号）
final listMonthProvider =
    NotifierProvider<MonthNotifier, DateTime>(MonthNotifier.new);

class MonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => DateTime(DateTime.now().year, DateTime.now().month);

  void shift(DateTime month) => state = DateTime(month.year, month.month);
}

/// 列表筛选条件（账户 / 储蓄方式 / 分类 / 关键词）
class TxFilter {
  final String? accountId;
  final String? savingVehicleId;
  final String? categoryId;
  final String? keyword;
  const TxFilter({
    this.accountId,
    this.savingVehicleId,
    this.categoryId,
    this.keyword,
  });

  bool get isEmpty =>
      accountId == null &&
      savingVehicleId == null &&
      categoryId == null &&
      (keyword == null || keyword!.isEmpty);

  TxFilter copyWith({
    String? accountId,
    String? savingVehicleId,
    String? categoryId,
    String? keyword,
    bool clearAccount = false,
    bool clearVehicle = false,
    bool clearCategory = false,
    bool clearKeyword = false,
  }) =>
      TxFilter(
        accountId: clearAccount ? null : (accountId ?? this.accountId),
        savingVehicleId:
            clearVehicle ? null : (savingVehicleId ?? this.savingVehicleId),
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        keyword: clearKeyword ? null : (keyword ?? this.keyword),
      );
}

final txFilterProvider =
    NotifierProvider<TxFilterNotifier, TxFilter>(TxFilterNotifier.new);

class TxFilterNotifier extends Notifier<TxFilter> {
  @override
  TxFilter build() => const TxFilter();

  void setAccount(String? id) =>
      state = state.copyWith(accountId: id, clearAccount: id == null);
  void setVehicle(String? id) =>
      state = state.copyWith(savingVehicleId: id, clearVehicle: id == null);
  void setCategory(String? id) =>
      state = state.copyWith(categoryId: id, clearCategory: id == null);
  void setKeyword(String? kw) => state = state.copyWith(
      keyword: (kw == null || kw.trim().isEmpty) ? null : kw.trim(),
      clearKeyword: kw == null || kw.trim().isEmpty);
  void reset() => state = const TxFilter();
}

/* ---------- 应用启动初始化 ---------- */

Future<void> bootstrap(WidgetRef ref) async {
  await ref.read(baseTypeProvider.notifier).load();
  await ref.read(accountingViewProvider.notifier).load();
  await ref.read(targetRatiosProvider.notifier).load();
  await ref.read(driftThresholdProvider.notifier).load();
  await ref.read(kellyDefaultTierProvider.notifier).load();
  // 周期记账：到期规则自动补记（每月一次）
  await ref.read(recurringRepoProvider).runDue(DateTime.now());
  // 每日首次启动固化资产快照（幂等），供首页「较昨日」对比
  await ref.read(snapshotRepoProvider).captureToday();
}
