import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_transaction.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/money_utils.dart';
import 'transaction_page.dart';

/// 流水条目的统一操作（编辑 / 删除），记账列表与账户明细共用。
class TxActions {
  /// 弹出操作单；title 为展示用的分类/类型名。
  static Future<void> show(BuildContext context, WidgetRef ref,
      AppTransaction t, {String? title}) async {
    final label = title ?? t.type.label;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('$label · ${MoneyUtil.format(t.amount)}',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                Text(DateUtil.displayDay(DateUtil.parseHappened(t.happenedAt)),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('编辑这笔记录'),
            onTap: () => Navigator.pop(ctx, 'edit'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppColors.accent),
            title: const Text('删除这笔记录',
                style: TextStyle(color: AppColors.accent)),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!context.mounted) return;
    if (action == 'edit') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TransactionPage(editTx: t)),
      );
    } else if (action == 'delete') {
      await delete(context, ref, t, label);
    }
  }

  /// 删除一笔逻辑交易（转账/投资连同对手行），并刷新全部派生数据。
  static Future<void> delete(BuildContext context, WidgetRef ref,
      AppTransaction t, String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这笔记录？'),
        content: Text('「$title ${MoneyUtil.format(t.amount)}」将被删除，'
            '账户余额会相应回滚。此操作不可撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('删除', style: TextStyle(color: AppColors.accent))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await ref.read(txRepoProvider).deleteLogical(t.id);
    invalidate(ref);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除'), duration: Duration(seconds: 1)));
  }

  /// 改动流水后刷新全部派生数据（余额/汇总/趋势/筛选列表）。
  static void invalidate(WidgetRef ref) {
    ref.invalidate(monthTxProvider);
    ref.invalidate(dailyAggProvider);
    ref.invalidate(recentTxProvider);
    ref.invalidate(breakdownByBaseProvider);
    ref.invalidate(totalByBaseProvider);
    ref.invalidate(assetBreakdownProvider);
    ref.invalidate(accountsWithBalanceProvider);
    ref.invalidate(savingVehiclesWithBalanceProvider);
    ref.invalidate(representativeVehiclesProvider);
    ref.invalidate(accountTxsProvider);
  }
}
