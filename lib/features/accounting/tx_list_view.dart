import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/account.dart';
import '../../models/app_transaction.dart';
import '../../models/asset_class.dart';
import '../../models/category.dart';
import '../../models/saving_vehicle.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/money_utils.dart';
import '../../utils/tx_display.dart';
import '../transaction/tx_actions.dart';

/// 列表视图：月份切换 + 账户/储蓄方式/分类筛选 + 本月收支汇总 + 倒序流水。
/// 转账/投资在库中是两行，此处按 related_id 合并为一条展示；点击可编辑或删除。
class TxListView extends ConsumerWidget {
  const TxListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(listMonthProvider);
    final mk = DateUtil.monthKey(month);
    final filter = ref.watch(txFilterProvider);
    final async = ref.watch(monthTxProvider(mk));
    final accounts = ref.watch(accountsWithBalanceProvider).value ?? const [];
    final categories = ref.watch(allCategoriesProvider).value ?? const [];
    final vehicles = ref.watch(allSavingVehiclesProvider).value ?? const [];

    final accountNames = {for (final a in accounts) a.id: a.name};
    final categoryNames = {for (final c in categories) c.id: c.name};

    return Column(
      children: [
        _monthHeader(context, ref, month),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: TextField(
            decoration: const InputDecoration(
              hintText: '搜索备注 / 分类 / 账户',
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 16),
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            ),
            onChanged: (v) => ref.read(txFilterProvider.notifier).setKeyword(v),
          ),
        ),
        _filterRow(context, ref, filter, accounts, categories, vehicles),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(monthTxProvider(mk));
              await ref.read(monthTxProvider(mk).future);
            },
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('加载失败：$e')),
              data: (rows) {
                final kw = filter.keyword?.toLowerCase();
                final merged = TxDisplay.mergeLogicalRows(rows).where((t) {
                  if (filter.accountId != null &&
                      t.accountId != filter.accountId) {
                    return false;
                  }
                  if (filter.savingVehicleId != null &&
                      t.savingVehicleId != filter.savingVehicleId) {
                    return false;
                  }
                  if (filter.categoryId != null &&
                      t.categoryId != filter.categoryId) {
                    return false;
                  }
                  if (kw != null && kw.isNotEmpty) {
                    final hay = [
                      t.note ?? '',
                      categoryNames[t.categoryId] ?? '',
                      accountNames[t.accountId] ?? '',
                      t.type.label,
                    ].join(' ').toLowerCase();
                    if (!hay.contains(kw)) return false;
                  }
                  return true;
                }).toList();

                var income = 0, expense = 0;
                for (final t in merged) {
                  if (t.type == TxType.income) income += t.amount;
                  if (t.type == TxType.expense) expense += t.amount;
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    _summaryCard(income, expense, !filter.isEmpty),
                    const SizedBox(height: 12),
                    if (merged.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 60),
                        child: Center(
                          child: Text(
                            filter.isEmpty ? '本月暂无记录' : '没有符合筛选条件的记录',
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        ),
                      )
                    else
                      ...merged.map((t) => _txTile(
                            context,
                            ref,
                            t,
                            accountNames[t.accountId],
                            t.categoryId == null
                                ? null
                                : categoryNames[t.categoryId],
                            t.peerAccountId == null
                                ? null
                                : accountNames[t.peerAccountId],
                          )),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _monthHeader(BuildContext context, WidgetRef ref, DateTime month) {
    final isCurrent = DateUtil.isSameMonth(month, DateTime.now());
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: () => ref.read(listMonthProvider.notifier).shift(
              DateTime(month.year, month.month - 1)),
        ),
        GestureDetector(
          onTap: () => ref.read(listMonthProvider.notifier).shift(DateTime.now()),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(DateUtil.monthTitle(month),
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink)),
              if (!isCurrent)
                const Text('点击回到本月',
                    style: TextStyle(fontSize: 10, color: AppColors.muted)),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          onPressed: () => ref.read(listMonthProvider.notifier).shift(
              DateTime(month.year, month.month + 1)),
        ),
      ],
    );
  }

  Widget _filterRow(BuildContext context, WidgetRef ref, TxFilter filter,
      List<Account> accounts, List<Category> categories,
      List<SavingVehicle> vehicles) {
    final accountName = accounts
        .where((a) => a.id == filter.accountId)
        .map((a) => a.name)
        .firstOrNull;
    final svName = vehicles
        .where((s) => s.id == filter.savingVehicleId)
        .map((s) => s.name)
        .firstOrNull;
    final catName = categories
        .where((c) => c.id == filter.categoryId)
        .map((c) => c.name)
        .firstOrNull;

    Widget chip({
      required String label,
      required bool active,
      required VoidCallback onTap,
      required VoidCallback onClear,
    }) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InputChip(
          label: Text(label, style: const TextStyle(fontSize: 12)),
          selected: active,
          onPressed: onTap,
          onDeleted: onClear,
          deleteIcon: Icon(active ? Icons.close : Icons.expand_more, size: 14),
          backgroundColor: AppColors.surface,
          selectedColor: AppColors.ink,
          labelStyle: TextStyle(
            color: active ? AppColors.surface : AppColors.ink,
            fontWeight: active ? FontWeight.w600 : FontWeight.normal,
          ),
          side: const BorderSide(color: AppColors.rule),
          visualDensity: VisualDensity.compact,
        ),
      );
    }

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          chip(
            label: accountName ?? '全部账户',
            active: filter.accountId != null,
            onTap: () => _pickAccountFilter(context, ref, accounts, filter),
            onClear: () => ref.read(txFilterProvider.notifier).setAccount(null),
          ),
          chip(
            label: svName ?? '全部储蓄方式',
            active: filter.savingVehicleId != null,
            onTap: () =>
                _pickVehicleFilter(context, ref, vehicles, accounts, filter),
            onClear: () => ref.read(txFilterProvider.notifier).setVehicle(null),
          ),
          chip(
            label: catName ?? '全部分类',
            active: filter.categoryId != null,
            onTap: () => _pickCategoryFilter(context, ref, categories, filter),
            onClear: () =>
                ref.read(txFilterProvider.notifier).setCategory(null),
          ),
          if (!filter.isEmpty)
            TextButton(
              onPressed: () => ref.read(txFilterProvider.notifier).reset(),
              child: const Text('重置', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  Future<void> _pickAccountFilter(BuildContext context, WidgetRef ref,
      List<Account> accounts, TxFilter filter) async {
    final picked = await showModalBottomSheet<String?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('按账户筛选',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          ListTile(
            title: const Text('全部账户'),
            trailing: filter.accountId == null ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(ctx, ''),
          ),
          ...accounts.map((a) => ListTile(
                title: Text(a.name),
                subtitle: Text(
                    a.isArchived ? '${a.type.label} · 已归档' : a.type.label),
                trailing:
                    a.id == filter.accountId ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, a.id),
              )),
        ]),
      ),
    );
    if (picked == null) return;
    ref.read(txFilterProvider.notifier).setAccount(picked.isEmpty ? null : picked);
    // 账户变更后原储蓄方式可能不属于该账户，一并清掉
    ref.read(txFilterProvider.notifier).setVehicle(null);
  }

  Future<void> _pickVehicleFilter(BuildContext context, WidgetRef ref,
      List<SavingVehicle> vehicles, List<Account> accounts, TxFilter filter) async {
    final names = {for (final a in accounts) a.id: a.name};
    final list = filter.accountId == null
        ? vehicles
        : vehicles.where((v) => v.accountId == filter.accountId).toList();
    final picked = await showModalBottomSheet<String?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('按储蓄方式筛选',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          ListTile(
            title: const Text('全部储蓄方式'),
            trailing: filter.savingVehicleId == null
                ? const Icon(Icons.check)
                : null,
            onTap: () => Navigator.pop(ctx, ''),
          ),
          ...list.map((v) => ListTile(
                title: Text(v.name),
                subtitle: Text(names[v.accountId] ?? ''),
                trailing: v.id == filter.savingVehicleId
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(ctx, v.id),
              )),
        ]),
      ),
    );
    if (picked == null) return;
    ref
        .read(txFilterProvider.notifier)
        .setVehicle(picked.isEmpty ? null : picked);
  }

  Future<void> _pickCategoryFilter(BuildContext context, WidgetRef ref,
      List<Category> categories, TxFilter filter) async {
    final expense = categories.where((c) => c.type == TxType.expense).toList();
    final income = categories.where((c) => c.type == TxType.income).toList();
    final picked = await showModalBottomSheet<String?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('按分类筛选',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          ListTile(
            title: const Text('全部分类'),
            trailing: filter.categoryId == null ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(ctx, ''),
          ),
          if (expense.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text('支出',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            ...expense.map((c) => ListTile(
                  title: Text(c.name),
                  trailing:
                      c.id == filter.categoryId ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(ctx, c.id),
                )),
          ],
          if (income.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text('收入',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            ...income.map((c) => ListTile(
                  title: Text(c.name),
                  trailing:
                      c.id == filter.categoryId ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(ctx, c.id),
                )),
          ],
        ]),
      ),
    );
    if (picked == null) return;
    ref
        .read(txFilterProvider.notifier)
        .setCategory(picked.isEmpty ? null : picked);
  }

  Widget _summaryCard(int income, int expense, bool filtered) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                  child:
                      _col('本月收入', MoneyUtil.format(income), AppColors.ink)),
              Container(width: 1, height: 36, color: AppColors.rule),
              Expanded(
                  child: _col(
                      '本月支出', MoneyUtil.format(expense), AppColors.accent)),
              Container(width: 1, height: 36, color: AppColors.rule),
              Expanded(
                  child: _col('结余', MoneyUtil.format(income - expense),
                      income - expense >= 0 ? AppColors.ink : AppColors.accent)),
            ],
          ),
          if (filtered) ...[
            const SizedBox(height: 8),
            const Text('以上为筛选后统计',
                style: TextStyle(fontSize: 10, color: AppColors.muted)),
          ],
        ],
      ),
    );
  }

  Widget _col(String label, String value, Color color) => Column(
        children: [
          Text(label,
              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: color)),
        ],
      );

  Widget _txTile(BuildContext context, WidgetRef ref, AppTransaction t,
      String? accountName, String? categoryName, String? peerAccountName) {
    final isOut = t.direction == Direction.output;
    final sign = isOut ? '-' : '+';
    final title = categoryName ?? t.type.label;
    final isDouble = TxDisplay.isDoubleLeg(t);
    final note = (t.note ?? '').trim();
    final acctLabel = accountName == null
        ? null
        : (isDouble
            ? '$accountName → ${peerAccountName ?? '对手账户'}'
            : accountName);
    final sub = <String>[
      DateUtil.displayDay(DateUtil.parseHappened(t.happenedAt)),
      ?acctLabel,
      if (note.isNotEmpty) note,
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.rule),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => TxActions.show(context, ref, t, title: title),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: isOut ? AppColors.accent : AppColors.ink,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(title,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink)),
                        ),
                        if (isDouble) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.bg2,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(t.type.label,
                                style: const TextStyle(
                                    fontSize: 10, color: AppColors.muted)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$sign${MoneyUtil.format(t.amount).substring(1)}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isOut ? AppColors.accent : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
