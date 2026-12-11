import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/asset_class.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/money_utils.dart';

/// 分类月度预算：给分类设上限，显示本月进度与超支提醒。
class BudgetPage extends ConsumerWidget {
  const BudgetPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(allCategoriesProvider).value ?? const [];
    final budgets = ref.watch(budgetsProvider).value ?? const <String, int>{};
    final monthKey = DateUtil.monthKey(DateTime.now());
    final rows = ref.watch(monthTxProvider(monthKey)).value ?? const [];

    final spent = <String, int>{};
    for (final t in rows) {
      if (t.type != TxType.expense) continue;
      final id = t.categoryId;
      if (id == null) continue;
      spent[id] = (spent[id] ?? 0) + t.amount;
    }

    // 显示：有预算的分类 + 本月已有支出的分类
    final shown = cats
        .where((c) => budgets.containsKey(c.id) || (spent[c.id] ?? 0) > 0)
        .toList();
    final totalBudget = budgets.values.fold<int>(0, (s, v) => s + v);
    final totalSpent =
        spent.entries.where((e) => budgets.containsKey(e.key)).fold<int>(
            0, (s, e) => s + e.value);
    final overCount = budgets.entries
        .where((e) => (spent[e.key] ?? 0) > e.value)
        .length;

    return Scaffold(
      appBar: AppBar(title: const Text('分类预算')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('本月已花 / 总预算',
                    style:
                        TextStyle(fontSize: 11, color: Color(0xFF9AA0A6))),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(MoneyUtil.format(totalSpent),
                        style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3, left: 4),
                      child: Text(' / ${MoneyUtil.format(totalBudget)}',
                          style: const TextStyle(
                              fontSize: 13, color: Color(0xFF9AA0A6))),
                    ),
                  ],
                ),
                if (overCount > 0) ...[
                  const SizedBox(height: 4),
                  Text('$overCount 个分类已超支',
                      style: const TextStyle(
                          fontSize: 11, color: Color(0xFFFF6B6B))),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text('还没有可设置预算的分类\n先记几笔账或新增分类后再来',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12, color: AppColors.muted, height: 1.8)),
              ),
            )
          else
            ...shown.map((c) {
              final limit = budgets[c.id] ?? 0;
              final used = spent[c.id] ?? 0;
              final ratio = limit > 0 ? (used / limit).clamp(0.0, 1.0) : 0.0;
              final over = limit > 0 && used > limit;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: over ? AppColors.accent : AppColors.rule),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(c.name,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Text(
                          limit > 0
                              ? '${MoneyUtil.format(used)} / ${MoneyUtil.format(limit)}'
                              : '已花 ${MoneyUtil.format(used)}',
                          style: TextStyle(
                              fontSize: 12,
                              color:
                                  over ? AppColors.accent : AppColors.muted),
                        ),
                        IconButton(
                          tooltip: '设置预算',
                          icon: const Icon(Icons.edit_outlined,
                              size: 16, color: AppColors.muted),
                          onPressed: () =>
                              _editBudget(context, ref, c.id, c.name, limit),
                        ),
                      ],
                    ),
                    if (limit > 0) ...[
                      const SizedBox(height: 2),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 5,
                          backgroundColor: AppColors.bg2,
                          valueColor: AlwaysStoppedAnimation(
                              over ? AppColors.accent : AppColors.ink),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        over
                            ? '超支 ${MoneyUtil.format(used - limit)}'
                            : '剩余 ${MoneyUtil.format(limit - used)}',
                        style: TextStyle(
                            fontSize: 10,
                            color: over
                                ? AppColors.accent
                                : AppColors.muted),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _editBudget(BuildContext context, WidgetRef ref,
      String categoryId, String name, int current) async {
    final ctrl = TextEditingController(
        text: current > 0 ? (current / 100).toStringAsFixed(2) : '');
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('「$name」月度预算'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: '预算金额（元）',
              hintText: '留空表示取消预算',
              isDense: true),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('保存')),
        ],
      ),
    );
    ctrl.dispose();
    if (raw == null) return;
    final fen = MoneyUtil.yuanToFen(raw);
    if (fen <= 0) {
      await ref.read(budgetRepoProvider).remove(categoryId);
    } else {
      await ref.read(budgetRepoProvider).set(categoryId, fen);
    }
    ref.invalidate(budgetsProvider);
  }
}
