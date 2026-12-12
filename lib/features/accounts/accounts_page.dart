import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/account.dart';
import '../../models/asset_class.dart';
import '../../models/saving_vehicle.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/money_utils.dart';
import '../transaction/tx_actions.dart';
import 'account_detail_page.dart';
import 'saving_plan_page.dart';

/// 账户管理页：账户（一级）列表 + 每个账户下的储蓄方式（二级）。
/// 支持新增/编辑账户、归档账户、新增自定义储蓄方式、归档储蓄方式。
class AccountsPage extends ConsumerStatefulWidget {
  const AccountsPage({super.key});

  @override
  ConsumerState<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends ConsumerState<AccountsPage> {
  final Set<String> _expanded = {};
  bool _showArchived = false;

  void _refresh([String? accountId]) {
    ref.invalidate(accountsWithBalanceProvider);
    ref.invalidate(accountsProvider);
    ref.invalidate(assetBreakdownProvider);
    ref.invalidate(breakdownByBaseProvider);
    ref.invalidate(totalByBaseProvider);
    ref.invalidate(representativeVehiclesProvider);
    if (accountId != null) {
      ref.invalidate(savingVehiclesWithBalanceProvider(accountId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(accountsWithBalanceProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('账户'),
        actions: [
          IconButton(
            tooltip: '储蓄法则测算',
            icon: const Icon(Icons.savings_outlined, color: AppColors.ink),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SavingPlanPage())),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (all) {
          final active = all.where((a) => !a.isArchived).toList();
          final archived = all.where((a) => a.isArchived).toList();
          final total = active.fold<int>(0, (s, a) => s + (a.balance ?? 0));
          if (active.isEmpty && archived.isEmpty) {
            return const Center(
              child: Text('还没有账户，点右上角 + 添加',
                  style: TextStyle(color: AppColors.muted)),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _totalCard(total),
              const SizedBox(height: 12),
              ..._groupedCards(active),
              if (archived.isNotEmpty) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () =>
                        setState(() => _showArchived = !_showArchived),
                    child: Text(
                      _showArchived
                          ? '收起已归档账户'
                          : '显示已归档账户（${archived.length}）',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
                ),
                if (_showArchived) ...archived.map(_accountCard),
              ],
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAccountDialog(),
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.surface,
        icon: const Icon(Icons.add),
        label: const Text('新增账户'),
      ),
    );
  }

  /// 按账户分组展示（现金 / 银行账户 / 电子钱包 / 信用账户 / 投资理财 / 充值卡）
  List<Widget> _groupedCards(List<Account> list) {
    final out = <Widget>[];
    for (final g in AccountGroup.values) {
      final items = list.where((a) => a.type.group == g).toList();
      if (items.isEmpty) continue;
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
        child: Row(
          children: [
            Text(g.label,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted)),
            const SizedBox(width: 6),
            Text('(${items.length})',
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        ),
      ));
      out.addAll(items.map(_accountCard));
    }
    return out;
  }

  Widget _totalCard(int total) {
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
          const Text('账户资产合计',
              style: TextStyle(color: Color(0xFF9AA0A6), fontSize: 13)),
          const SizedBox(height: 6),
          Text(MoneyUtil.format(total),
              style: const TextStyle(
                  color: AppColors.surface,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5)),
          const SizedBox(height: 4),
          const Text('点击账户可展开其储蓄方式 · 右上角可做储蓄法则测算',
              style: TextStyle(color: Color(0xFF9AA0A6), fontSize: 12)),
        ],
      ),
    );
  }

  Widget _accountCard(Account a) {
    final open = _expanded.contains(a.id);
    final archived = a.isArchived;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: archived ? AppColors.bg2 : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(
                () => open ? _expanded.remove(a.id) : _expanded.add(a.id)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                        color: archived
                            ? AppColors.nonMonth
                            : AssetColors.forClass(a.assetClass.code),
                        shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.name,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: archived ? AppColors.muted : AppColors.ink),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${a.type.label} · ${a.assetClass.label}'
                          '${archived ? ' · 已归档' : ''}',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    MoneyUtil.format(a.balance ?? 0),
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: archived ? AppColors.muted : AppColors.ink),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert,
                        size: 18, color: AppColors.muted),
                    onSelected: (v) {
                      if (v == 'detail') _openDetail(a);
                      if (v == 'edit') _openAccountDialog(a);
                      if (v == 'up') _moveAccount(a, -1);
                      if (v == 'down') _moveAccount(a, 1);
                      if (v == 'archive') _toggleAccountArchive(a);
                      if (v == 'delete') _deleteAccount(a);
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                          value: 'detail', child: Text('查看流水明细')),
                      const PopupMenuItem(value: 'edit', child: Text('编辑账户')),
                      if (!archived) ...[
                        const PopupMenuItem(value: 'up', child: Text('上移')),
                        const PopupMenuItem(value: 'down', child: Text('下移')),
                      ],
                      PopupMenuItem(
                        value: 'archive',
                        child: Text(archived ? '恢复账户' : '归档账户'),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('删除账户',
                            style: TextStyle(color: AppColors.accent)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (open && !archived) ...[
            const Divider(height: 1),
            _svSection(a),
          ],
        ],
      ),
    );
  }

  Widget _svSection(Account a) {
    final async = ref.watch(savingVehiclesWithBalanceProvider(a.id));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(12),
          child: Center(
              child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))),
        ),
        error: (e, _) => Text('加载失败：$e',
            style: const TextStyle(color: AppColors.accent, fontSize: 12)),
        data: (list) {
          final active = list.where((s) => !s.isArchived).toList();
          final archived = list.where((s) => s.isArchived).toList();
          return Column(
            children: [
              ...active.map((s) => _svRow(a, s, false)),
              ...archived.map((s) => _svRow(a, s, true)),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _openSavingVehicleDialog(a),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('添加储蓄方式'),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.ink,
                      textStyle: const TextStyle(fontSize: 13)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _svRow(Account a, SavingVehicle s, bool archived) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
                color: archived
                    ? AppColors.nonMonth
                    : AssetColors.forClass(s.assetClass.code),
                shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  style: TextStyle(
                      fontSize: 13,
                      color: archived ? AppColors.muted : AppColors.ink),
                ),
                const SizedBox(height: 1),
                Text(
                  [
                    s.assetClass.label,
                    if (s.investable) '计入可投资',
                    if (s.annualRate != null)
                      '年化 ${s.annualRate!.toStringAsFixed(2)}%',
                    if (s.termMonths != null) '期限 ${s.termMonths} 个月',
                    if (s.isDefault) '默认承接初始余额',
                    if (archived) '已归档',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 10, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Text(
            MoneyUtil.format(s.balance ?? 0),
            style: TextStyle(
                fontSize: 13,
                color: archived ? AppColors.muted : AppColors.ink),
          ),
          if (s.isDefault)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Icon(Icons.lock_outline, size: 14, color: AppColors.muted),
            )
          else
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_horiz,
                  size: 16, color: AppColors.muted),
              onSelected: (v) {
                if (v == 'default') _setDefault(a, s);
                if (v == 'edit') _openSavingVehicleDialog(a, s);
                if (v == 'archive') _toggleSvArchive(a, s);
              },
              itemBuilder: (_) => [
                if (!archived && !s.isDefault)
                  const PopupMenuItem(value: 'default', child: Text('设为默认')),
                const PopupMenuItem(value: 'edit', child: Text('编辑')),
                PopupMenuItem(
                    value: 'archive',
                    child: Text(archived ? '恢复' : '归档')),
              ],
            ),
        ],
      ),
    );
  }

  /* ---------- 交互 ---------- */

  Future<void> _openAccountDialog([Account? account]) async {
    final form = await showDialog<_AccountForm>(
      context: context,
      builder: (_) => _AccountDialog(account: account),
    );
    if (form == null) return;
    final repo = ref.read(accountRepoProvider);
    if (account == null) {
      await repo.createAccount(
        name: form.name,
        type: form.type,
        assetClass: form.assetClass,
        initialBalanceFen: form.initialBalance,
      );
      _refresh();
    } else {
      await repo.updateAccount(
        account.id,
        name: form.name,
        type: form.type,
        assetClass: form.assetClass,
        initialBalance: form.initialBalance,
      );
      _refresh(account.id);
    }
  }

  Future<void> _toggleAccountArchive(Account a) async {
    final archiving = !a.isArchived;
    if (archiving) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('归档账户'),
          content: Text('归档「${a.name}」后，其下所有储蓄方式一并归档，'
              '不再计入资产统计。历史流水保留，可随时恢复。'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('确认归档')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await ref.read(accountRepoProvider).setAccountArchived(a.id, archiving);
    _refresh(a.id);
  }

  /// 删除账户：连同其储蓄方式与该账户的全部流水一并删除，不可恢复。
  Future<void> _deleteAccount(Account a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除账户'),
        content: Text('「${a.name}」及其下所有储蓄方式、该账户的全部流水都会被永久删除，'
            '余额与统计会立即相应减少，且无法恢复。\n\n'
            '如果只是想暂时不计入资产，建议改用「归档账户」。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('永久删除',
                  style: TextStyle(color: AppColors.accent))),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(accountRepoProvider).deleteAccount(a.id);
    _expanded.remove(a.id);
    TxActions.invalidate(ref);
    _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已删除「${a.name}」'), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _openSavingVehicleDialog(Account a,
      [SavingVehicle? sv]) async {
    final form = await showDialog<_SvForm>(
      context: context,
      builder: (_) => _SavingVehicleDialog(account: a, vehicle: sv),
    );
    if (form == null) return;
    final repo = ref.read(accountRepoProvider);
    if (sv == null) {
      await repo.addSavingVehicle(
        accountId: a.id,
        name: form.name,
        assetClass: form.assetClass,
        investable: form.investable,
        annualRate: form.annualRate,
        termMonths: form.termMonths,
      );
    } else {
      await repo.updateSavingVehicle(
        sv.id,
        name: form.name,
        assetClass: form.assetClass,
        investable: form.investable,
        annualRate: form.annualRate,
        termMonths: form.termMonths,
      );
    }
    _refresh(a.id);
  }

  Future<void> _toggleSvArchive(Account a, SavingVehicle s) async {
    await ref
        .read(accountRepoProvider)
        .setSavingVehicleArchived(s.id, !s.isArchived);
    _refresh(a.id);
  }

  Future<void> _setDefault(Account a, SavingVehicle s) async {
    await ref.read(accountRepoProvider).setDefaultSavingVehicle(a.id, s.id);
    _refresh(a.id);
  }

  Future<void> _moveAccount(Account a, int delta) async {
    await ref.read(accountRepoProvider).moveAccount(a.id, delta);
    _refresh();
  }

  void _openDetail(Account a) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AccountDetailPage(accountId: a.id, accountName: a.name),
      ),
    );
  }
}

/* ---------- 表单结果 ---------- */

class _AccountForm {
  final String name;
  final AccountType type;
  final AssetClass assetClass;
  final int initialBalance;
  _AccountForm(this.name, this.type, this.assetClass, this.initialBalance);
}

class _SvForm {
  final String name;
  final AssetClass assetClass;
  final bool investable;
  final double? annualRate;
  final int? termMonths;
  _SvForm(this.name, this.assetClass, this.investable, this.annualRate,
      this.termMonths);
}

AssetClass _defaultAssetFor(AccountType type) => type.defaultAssetClass;

/* ---------- 新增/编辑账户弹窗 ---------- */

class _AccountDialog extends StatefulWidget {
  final Account? account;
  const _AccountDialog({this.account});

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _balanceCtrl;
  late AccountType _type;
  late AssetClass _assetClass;

  @override
  void initState() {
    super.initState();
    final a = widget.account;
    _nameCtrl = TextEditingController(text: a?.name ?? '');
    _balanceCtrl = TextEditingController(
        text: a == null ? '' : (a.initialBalance / 100).toStringAsFixed(2));
    _type = a?.type ?? AccountType.bank;
    _assetClass = a?.assetClass ?? _defaultAssetFor(_type);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  /// 两级选择：先选分组（现金/银行/钱包/信用/理财/充值卡），再选具体类型
  Future<AccountType?> _pickAccountType(BuildContext context) async {
    final group = await showModalBottomSheet<AccountGroup>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('选择账户分组',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
            ...AccountGroup.values.map((g) => ListTile(
                  dense: true,
                  leading: Icon(_groupIcon(g),
                      size: 20, color: AppColors.ink),
                  title: Text(g.label, style: const TextStyle(fontSize: 14)),
                  trailing:
                      const Icon(Icons.chevron_right, size: 18,
                          color: AppColors.muted),
                  onTap: () => Navigator.pop(ctx, g),
                )),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (group == null || !context.mounted) return null;
    return showModalBottomSheet<AccountType>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('${group.label} · 选择类型',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: group.types
                    .map((t) => ListTile(
                          dense: true,
                          title: Text(t.label,
                              style: const TextStyle(fontSize: 14)),
                          subtitle: Text(t.defaultAssetClass.label,
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.muted)),
                          trailing: const Icon(Icons.chevron_right,
                              size: 18, color: AppColors.muted),
                          onTap: () => Navigator.pop(ctx, t),
                        ))
                    .toList(),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  IconData _groupIcon(AccountGroup g) {
    switch (g) {
      case AccountGroup.cash:
        return Icons.payments_outlined;
      case AccountGroup.bank:
        return Icons.account_balance_outlined;
      case AccountGroup.wallet:
        return Icons.account_balance_wallet_outlined;
      case AccountGroup.credit:
        return Icons.credit_card_outlined;
      case AccountGroup.invest:
        return Icons.trending_up;
      case AccountGroup.card:
        return Icons.card_giftcard_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.account != null;
    return AlertDialog(
      title: Text(isEdit ? '编辑账户' : '新增账户'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              autofocus: !isEdit,
              decoration: const InputDecoration(
                  labelText: '账户名称', hintText: '如：招商银行 / 支付宝'),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () async {
                final t = await _pickAccountType(context);
                if (t == null) return;
                setState(() {
                  _type = t;
                  _assetClass = _defaultAssetFor(t);
                });
              },
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: '账户类型',
                  suffixIcon: Icon(Icons.chevron_right, size: 18),
                ),
                child: Text('${_type.group.label} · ${_type.label}',
                    style: const TextStyle(fontSize: 14)),
              ),
            ),
            const SizedBox(height: 12),
            const Text('归属资产类别',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: AssetClass.values.map((c) {
                final selected = _assetClass == c;
                return ChoiceChip(
                  label: Text(c.label, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: AppColors.ink,
                  labelStyle: TextStyle(
                      fontSize: 12,
                      color: selected ? AppColors.surface : AppColors.ink),
                  backgroundColor: AppColors.bg2,
                  side: BorderSide(
                      color: selected ? AppColors.ink : AppColors.rule),
                  onSelected: (_) => setState(() => _assetClass = c),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _balanceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: '初始余额（元）', hintText: '0.00'),
            ),
            const SizedBox(height: 8),
            const Text('新增账户会自动带出该类型的预设储蓄方式',
                style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('取消')),
        TextButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) return;
            Navigator.pop(
              context,
              _AccountForm(
                name,
                _type,
                _assetClass,
                MoneyUtil.yuanToFen(_balanceCtrl.text),
              ),
            );
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/* ---------- 新增/编辑储蓄方式弹窗 ---------- */

class _SavingVehicleDialog extends StatefulWidget {
  final Account account;
  final SavingVehicle? vehicle;
  const _SavingVehicleDialog({required this.account, this.vehicle});

  @override
  State<_SavingVehicleDialog> createState() => _SavingVehicleDialogState();
}

class _SavingVehicleDialogState extends State<_SavingVehicleDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _rateCtrl;
  late final TextEditingController _termCtrl;
  late AssetClass _assetClass;
  late bool _investable;

  @override
  void initState() {
    super.initState();
    final v = widget.vehicle;
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _rateCtrl = TextEditingController(
        text: v?.annualRate == null ? '' : v!.annualRate!.toStringAsFixed(2));
    _termCtrl = TextEditingController(
        text: v?.termMonths == null ? '' : '${v!.termMonths}');
    _assetClass = v?.assetClass ?? widget.account.assetClass;
    _investable = v?.investable ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _rateCtrl.dispose();
    _termCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.vehicle != null;
    return AlertDialog(
      title: Text(isEdit ? '编辑储蓄方式' : '添加储蓄方式'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '归属账户：${widget.account.name}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _nameCtrl,
              autofocus: !isEdit,
              decoration: const InputDecoration(
                  labelText: '储蓄方式名称',
                  hintText: '如：3年期大额存单 / 余额宝'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<AssetClass>(
              initialValue: _assetClass,
              decoration: const InputDecoration(labelText: '归属资产类别'),
              items: AssetClass.values
                  .map((c) => DropdownMenuItem(
                      value: c,
                      child: Text(c.label, style: const TextStyle(fontSize: 14))))
                  .toList(),
              onChanged: (c) {
                if (c != null) setState(() => _assetClass = c);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _rateCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: '年化利率（%，可选）', hintText: '2.10'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _termCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: '期限（月，可选）', hintText: '如：36'),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _investable,
              onChanged: (v) => setState(() => _investable = v),
              title: const Text('计入可投资资金', style: TextStyle(fontSize: 14)),
              subtitle: const Text('关闭后仅计入净资产基数',
                  style: TextStyle(fontSize: 11, color: AppColors.muted)),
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
            if (name.isEmpty) return;
            final rate = double.tryParse(_rateCtrl.text.trim());
            final term = int.tryParse(_termCtrl.text.trim());
            Navigator.pop(
              context,
              _SvForm(
                name,
                _assetClass,
                _investable,
                rate == null || rate <= 0 ? null : rate,
                term == null || term <= 0 ? null : term,
              ),
            );
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
