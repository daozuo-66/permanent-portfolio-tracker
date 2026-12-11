import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/account.dart';
import '../../models/asset_class.dart';
import '../../models/recurring_rule.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/money_utils.dart';
import '../transaction/tx_actions.dart';

/// 周期记账：管理每月固定项目（房租、工资、定投），到期自动补记。
class RecurringPage extends ConsumerWidget {
  const RecurringPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recurringRulesProvider);
    final accounts = ref.watch(accountsWithBalanceProvider).value ?? const [];
    final names = {for (final a in accounts) a.id: a.name};

    return Scaffold(
      appBar: AppBar(
        title: const Text('周期记账'),
        actions: [
          IconButton(
            tooltip: '新增规则',
            icon: const Icon(Icons.add),
            onPressed: () => _addRule(context, ref, accounts),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (rules) {
          if (rules.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('还没有周期记账规则',
                        style: TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 8),
                    const Text('例如：每月 1 日房租 3000、每月 10 日工资 15000',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 11, color: AppColors.muted, height: 1.6)),
                    const SizedBox(height: 16),
                    FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppColors.ink),
                      onPressed: () => _addRule(context, ref, accounts),
                      child: const Text('新增规则'),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bg2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  '到期后打开应用会自动补记一笔，同一个月只补一次；补记的流水可在记账列表里查看与修改。',
                  style: TextStyle(
                      fontSize: 11, color: AppColors.muted, height: 1.6),
                ),
              ),
              const SizedBox(height: 12),
              ...rules.map((r) => _ruleCard(context, ref, r, names[r.accountId])),
            ],
          );
        },
      ),
    );
  }

  Widget _ruleCard(BuildContext context, WidgetRef ref, RecurringRule r,
      String? accountName) {
    final isOut = r.type == TxType.expense;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.rule),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(r.name,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: r.enabled
                                ? AppColors.ink
                                : AppColors.muted)),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppColors.bg2,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text('每月 ${r.dayOfMonth} 日',
                          style: const TextStyle(
                              fontSize: 10, color: AppColors.muted)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${r.type.label} · ${accountName ?? '账户已删除'}'
                  '${r.lastRun == null ? '' : ' · 上次 ${r.lastRun}'}',
                  style:
                      const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Text(
            '${isOut ? '-' : '+'}${MoneyUtil.format(r.amount).substring(1)}',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isOut ? AppColors.accent : AppColors.ink),
          ),
          Switch(
            value: r.enabled,
            onChanged: (v) async {
              await ref.read(recurringRepoProvider).setEnabled(r.id, v);
              ref.invalidate(recurringRulesProvider);
            },
          ),
          IconButton(
            tooltip: '删除规则',
            icon: const Icon(Icons.delete_outline,
                size: 18, color: AppColors.muted),
            onPressed: () => _delete(context, ref, r),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, RecurringRule r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这条周期规则？'),
        content: Text('「${r.name}」将不再自动补记，已补记的流水不受影响。'),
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
    if (ok != true) return;
    await ref.read(recurringRepoProvider).remove(r.id);
    ref.invalidate(recurringRulesProvider);
  }

  Future<void> _addRule(
      BuildContext context, WidgetRef ref, List<Account> accounts) async {
    final form = await showDialog<_RuleForm>(
      context: context,
      builder: (_) => _RuleDialog(accounts: accounts),
    );
    if (form == null) return;
    await ref.read(recurringRepoProvider).add(
          name: form.name,
          type: form.type,
          amount: form.amount,
          accountId: form.accountId,
          dayOfMonth: form.dayOfMonth,
        );
    ref.invalidate(recurringRulesProvider);
    TxActions.invalidate(ref);
  }
}

class _RuleForm {
  final String name;
  final TxType type;
  final int amount;
  final String accountId;
  final int dayOfMonth;
  const _RuleForm(this.name, this.type, this.amount, this.accountId,
      this.dayOfMonth);
}

class _RuleDialog extends StatefulWidget {
  final List<Account> accounts;
  const _RuleDialog({required this.accounts});

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _dayCtrl = TextEditingController(text: '1');
  TxType _type = TxType.expense;
  String? _accountId;

  @override
  void initState() {
    super.initState();
    if (widget.accounts.isNotEmpty) {
      _accountId = widget.accounts.first.id;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _dayCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('新增周期记账'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                  labelText: '名称', hintText: '如：房租 / 工资', isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: '金额（元）', isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _dayCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: '每月几号', hintText: '1–28', isDense: true),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<TxType>(
              initialValue: _type,
              isDense: true,
              decoration: const InputDecoration(labelText: '类型', isDense: true),
              items: [TxType.expense, TxType.income]
                  .map((t) => DropdownMenuItem(
                      value: t,
                      child: Text(t.label,
                          style: const TextStyle(fontSize: 14))))
                  .toList(),
              onChanged: (t) {
                if (t != null) setState(() => _type = t);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _accountId,
              isDense: true,
              decoration: const InputDecoration(labelText: '账户', isDense: true),
              items: widget.accounts
                  .map((a) => DropdownMenuItem<String>(
                        value: a.id,
                        child: Text(a.name,
                            style: const TextStyle(fontSize: 14),
                            overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (id) {
                if (id != null) setState(() => _accountId = id);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('取消')),
        TextButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            final amount = MoneyUtil.yuanToFen(_amountCtrl.text);
            final day = int.tryParse(_dayCtrl.text.trim()) ?? 1;
            if (name.isEmpty || amount <= 0 || _accountId == null) return;
            Navigator.pop(
              context,
              _RuleForm(name, _type, amount, _accountId!,
                  day.clamp(1, 28)),
            );
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
