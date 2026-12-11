import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/account.dart';
import '../../models/app_transaction.dart';
import '../../models/asset_class.dart';
import '../../models/saving_vehicle.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/money_utils.dart';
import '../../utils/tx_display.dart';
import '../transaction/tx_actions.dart';

/// 账户明细：某账户的余额、收支合计与全部流水（最近 200 条）。
/// 条目点击可编辑 / 删除，与记账列表共用同一套操作。
class AccountDetailPage extends ConsumerWidget {
  final String accountId;
  final String accountName;
  const AccountDetailPage({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txsAsync = ref.watch(accountTxsProvider(accountId));
    final account = (ref.watch(accountsWithBalanceProvider).value ?? const [])
        .where((a) => a.id == accountId)
        .firstOrNull;
    final vehicles = ref.watch(allSavingVehiclesProvider).value ?? const [];
    final categories = ref.watch(allCategoriesProvider).value ?? const [];
    final categoryNames = {for (final c in categories) c.id: c.name};
    final vehicleNames = {for (final v in vehicles) v.id: v.name};

    return Scaffold(
      appBar: AppBar(
        title: Text(accountName),
        actions: [
          IconButton(
            tooltip: '余额校准',
            icon: const Icon(Icons.tune, color: AppColors.ink),
            onPressed: () => _calibrate(context, ref, account, vehicles),
          ),
        ],
      ),
      body: txsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (rows) {
          final merged = TxDisplay.mergeLogicalRows(rows);
          var income = 0, expense = 0;
          for (final t in merged) {
            if (t.type == TxType.income) income += t.amount;
            if (t.type == TxType.expense) expense += t.amount;
          }
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(accountTxsProvider(accountId));
              await ref.read(accountTxsProvider(accountId).future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                _header(account?.balance ?? 0, account, income, expense),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text('流水明细',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 6),
                    Text('${merged.length} 笔',
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.muted)),
                  ],
                ),
                const SizedBox(height: 8),
                if (merged.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text('该账户暂无流水',
                          style: TextStyle(color: AppColors.muted)),
                    ),
                  )
                else
                  ...merged.map((t) => _tile(
                        context,
                        ref,
                        t,
                        categoryNames[t.categoryId],
                        vehicleNames[t.savingVehicleId],
                      )),
              ],
            ),
          );
        },
      ),
    );
  }

  /// 余额校准：把账面余额对齐到真实余额，差额记一条「调账」流水。
  Future<void> _calibrate(BuildContext context, WidgetRef ref, Account? account,
      List<SavingVehicle> vehicles) async {
    if (account == null) return;
    final current = account.balance ?? 0;
    final actual = await showDialog<int>(
      context: context,
      builder: (_) => _AmountDialog(
        title: '余额校准',
        subtitle: '当前账面 ${MoneyUtil.format(current)}，输入真实余额后自动补记差额',
        initialFen: current,
      ),
    );
    if (actual == null || !context.mounted) return;
    final diff = actual - current;
    if (diff == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('账面与真实余额一致，无需校准'),
          duration: Duration(seconds: 1)));
      return;
    }
    final sv = vehicles
        .where((v) => v.accountId == account.id && v.isDefault)
        .firstOrNull;
    await ref.read(txRepoProvider).insertAdjust(
          accountId: account.id,
          diffFen: diff,
          savingVehicleId: sv?.id,
        );
    TxActions.invalidate(ref);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('已校准，${diff > 0 ? '补记收入' : '补记支出'} '
            '${MoneyUtil.format(diff.abs())}'),
        duration: const Duration(seconds: 2)));
  }

  Widget _header(int balance, Account? account, int income, int expense) {
    final subtitle = account == null
        ? ''
        : '${account.type.label} · ${account.assetClass.label}'
            '${account.isArchived ? ' · 已归档' : ''}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('当前余额${subtitle.isEmpty ? '' : ' · $subtitle'}',
              style: const TextStyle(color: Color(0xFF9AA0A6), fontSize: 12)),
          const SizedBox(height: 6),
          Text(MoneyUtil.format(balance),
              style: const TextStyle(
                  color: AppColors.surface,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5)),
          const SizedBox(height: 10),
          Row(
            children: [
              _stat('累计收入', income, const Color(0xFFE4E4E7)),
              const SizedBox(width: 18),
              _stat('累计支出', expense, AppColors.accent),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, int amount, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: Color(0xFF9AA0A6), fontSize: 11)),
        const SizedBox(height: 2),
        Text(MoneyUtil.format(amount),
            style: TextStyle(
                color: color, fontSize: 14, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _tile(BuildContext context, WidgetRef ref, AppTransaction t,
      String? categoryName, String? vehicleName) {
    final isOut = t.direction == Direction.output;
    final title = categoryName ?? t.type.label;
    final note = (t.note ?? '').trim();
    final peer = t.peerAccountId != null && TxDisplay.isDoubleLeg(t)
        ? '（${t.type.label}${isOut ? '转出' : '转入'}）'
        : '';
    final sub = <String>[
      DateUtil.displayDay(DateUtil.parseHappened(t.happenedAt)),
      ?vehicleName,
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$title$peer',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink)),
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
                '${isOut ? '-' : '+'}${MoneyUtil.format(t.amount).substring(1)}',
                style: TextStyle(
                  fontSize: 15,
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

/// 输入金额（元）并返回（分）的对话框，controller 由自身 State 管理。
class _AmountDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final int initialFen;
  const _AmountDialog({
    required this.title,
    required this.subtitle,
    required this.initialFen,
  });

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
        text: (widget.initialFen / 100).toStringAsFixed(2));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.subtitle,
              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
                labelText: '真实余额（元）', isDense: true),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('取消')),
        TextButton(
          onPressed: () =>
              Navigator.pop(context, MoneyUtil.yuanToFen(_ctrl.text)),
          child: const Text('确认'),
        ),
      ],
    );
  }
}
