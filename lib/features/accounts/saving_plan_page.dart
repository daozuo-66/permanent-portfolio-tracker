import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/account.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/money_utils.dart';
import '../../utils/saving_rules.dart';

/// 储蓄法则：按账户总额把资金拆成生活/储蓄/投资/保障几份，给出金额建议。
class SavingPlanPage extends ConsumerStatefulWidget {
  const SavingPlanPage({super.key});

  @override
  ConsumerState<SavingPlanPage> createState() => _SavingPlanPageState();
}

class _SavingPlanPageState extends ConsumerState<SavingPlanPage> {
  final TextEditingController _totalCtrl = TextEditingController();
  SavingRule _rule = SavingRules.r333;
  String? _accountId; // null = 全部账户合计
  bool _inited = false;

  @override
  void dispose() {
    _totalCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsWithBalanceProvider).value ?? const [];
    final active = accounts.where((a) => !a.isArchived).toList();
    final allTotal = active.fold<int>(0, (s, a) => s + (a.balance ?? 0));

    if (!_inited) {
      _inited = true;
      _totalCtrl.text = (allTotal / 100).toStringAsFixed(2);
    }

    final totalFen = MoneyUtil.yuanToFen(_totalCtrl.text);
    final amounts = SavingRules.allocate(_rule, totalFen);
    final totalLabel = _accountId == null
        ? '全部账户合计'
        : (active.where((a) => a.id == _accountId).map((a) => a.name).firstOrNull ??
            '账户余额');

    return Scaffold(
      appBar: AppBar(
        title: const Text('储蓄法则'),
        actions: [
          IconButton(
            tooltip: '复制方案',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () => _copy(totalFen, totalLabel),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _inputCard(active),
          const SizedBox(height: 12),
          _ruleChips(),
          const SizedBox(height: 12),
          _resultCard(amounts, totalFen),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
              onPressed: () => _generateVehicles(active, totalFen),
              icon: const Icon(Icons.playlist_add, size: 18),
              label: const Text('按方案生成储蓄方式'),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.bg2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              '提示：本页只按比例给出金额建议，不改动已有账目。'
              '可到「账户」页为对应账户新增储蓄方式（如活期、3 年定期、货币基金），'
              '再用记账把资金在各方式间划转。比例仅为常见经验法则，不构成投资建议。',
              style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputCard(List<Account> accounts) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('计算基数',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          TextField(
            controller: _totalCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: '总额（元）',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            initialValue: _accountId,
            isDense: true,
            decoration: const InputDecoration(
                labelText: '按账户余额填入', isDense: true),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('全部账户合计')),
              ...accounts.map((a) => DropdownMenuItem<String?>(
                    value: a.id,
                    child: Text(
                        '${a.name} · ${MoneyUtil.format(a.balance ?? 0)}',
                        overflow: TextOverflow.ellipsis),
                  )),
            ],
            onChanged: (id) {
              setState(() {
                _accountId = id;
                final fen = id == null
                    ? accounts.fold<int>(0, (s, a) => s + (a.balance ?? 0))
                    : (accounts
                            .where((a) => a.id == id)
                            .map((a) => a.balance ?? 0)
                            .firstOrNull ??
                        0);
                _totalCtrl.text = (fen / 100).toStringAsFixed(2);
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _ruleChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: SavingRules.all.map((r) {
        final sel = r.code == _rule.code;
        return ChoiceChip(
          label: Text(r.name),
          selected: sel,
          onSelected: (_) => setState(() => _rule = r),
          selectedColor: AppColors.ink,
          labelStyle: TextStyle(
              color: sel ? AppColors.surface : AppColors.ink,
              fontWeight: sel ? FontWeight.w600 : FontWeight.normal),
          backgroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.rule),
        );
      }).toList(),
    );
  }

  Widget _resultCard(List<int> amounts, int totalFen) {
    final allocated = amounts.fold<int>(0, (s, v) => s + v);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_rule.name,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(_rule.subtitle,
              style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          const SizedBox(height: 12),
          for (var i = 0; i < _rule.parts.length; i++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 5),
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                      color: AppColors.ink, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(_rule.parts[i].label,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink)),
                          const SizedBox(width: 6),
                          Text(
                              '${(_rule.parts[i].ratio * 100).toStringAsFixed(1)}%',
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.muted)),
                          const Spacer(),
                          Text(MoneyUtil.format(amounts[i]),
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(_rule.parts[i].note,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
            if (i != _rule.parts.length - 1)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(height: 1),
              ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('合计',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const Spacer(),
              Text(MoneyUtil.format(allocated),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: allocated == totalFen
                          ? AppColors.ink
                          : AppColors.accent)),
              if (allocated != totalFen) ...[
                const SizedBox(width: 6),
                const Text('与总额不一致',
                    style:
                        TextStyle(fontSize: 10, color: AppColors.accent)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// 按当前法则在目标账户批量创建储蓄方式（同名已存在的跳过，不覆盖金额）。
  Future<void> _generateVehicles(List<Account> accounts, int totalFen) async {
    if (accounts.isEmpty) {
      _toast('还没有可用账户，请先到账户页新增账户');
      return;
    }
    final targetId = _accountId ?? await _pickAccount(accounts);
    if (targetId == null || !mounted) return;
    final target = accounts.firstWhere((a) => a.id == targetId);
    final templates = SavingRules.templates(_rule);
    final amounts = SavingRules.allocate(_rule, totalFen);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('在「${target.name}」生成储蓄方式？'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('将新增以下储蓄方式（已存在的同名项自动跳过）：',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 8),
              for (var i = 0; i < templates.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '· ${templates[i].name}（${templates[i].assetClass.label}'
                    '，${templates[i].investable ? '计入可投资' : '不计入可投资'}）'
                    '${totalFen > 0 ? ' 建议 ${MoneyUtil.format(amounts[i])}' : ''}',
                    style: const TextStyle(fontSize: 12, height: 1.5),
                  ),
                ),
              const SizedBox(height: 6),
              const Text('只会新增储蓄方式，不改动任何已有金额与流水。',
                  style: TextStyle(fontSize: 11, color: AppColors.muted)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认生成')),
        ],
      ),
    );
    if (ok != true) return;

    final repo = ref.read(accountRepoProvider);
    final existing =
        await repo.savingVehicles(targetId, includeArchived: true);
    final names = existing.map((s) => s.name.trim()).toSet();
    var added = 0;
    for (final t in templates) {
      if (names.contains(t.name.trim())) continue;
      await repo.addSavingVehicle(
        accountId: targetId,
        name: t.name,
        assetClass: t.assetClass,
        investable: t.investable,
      );
      added++;
    }
    if (!mounted) return;
    setState(() => _accountId = targetId);
    ref.invalidate(accountsWithBalanceProvider);
    ref.invalidate(savingVehiclesWithBalanceProvider);
    ref.invalidate(allSavingVehiclesProvider);
    ref.invalidate(assetBreakdownProvider);
    ref.invalidate(representativeVehiclesProvider);
    _toast(added == 0
        ? '该账户已存在同名储蓄方式，未新增'
        : '已在「${target.name}」新增 $added 个储蓄方式');
  }

  Future<String?> _pickAccount(List<Account> accounts) async {
    return showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('选择要生成储蓄方式的账户',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          ...accounts.map((a) => ListTile(
                title: Text(a.name),
                subtitle: Text(
                    '${a.type.label} · ${MoneyUtil.format(a.balance ?? 0)}'),
                onTap: () => Navigator.pop(ctx, a.id),
              )),
        ]),
      ),
    );
  }

  Future<void> _copy(int totalFen, String totalLabel) async {    if (totalFen <= 0) {
      _toast('请先填写大于 0 的总额');
      return;
    }
    await Clipboard.setData(
        ClipboardData(text: SavingRules.toText(_rule, totalFen, totalLabel)));
    if (!mounted) return;
    _toast('方案已复制到剪贴板');
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg), duration: const Duration(seconds: 2)));
  }
}
