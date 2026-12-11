import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/asset_class.dart';
import '../../models/saving_vehicle.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/backup_codec.dart';
import '../../utils/export_utils.dart';
import '../../utils/kelly_calc.dart';
import '../../utils/pin_hash.dart';
import '../budget/budget_page.dart';
import '../lock/lock_gate.dart';
import '../lock/pin_dialog.dart';
import '../recurring/recurring_page.dart';

/// 设置页：资产配置参数、凯利默认档位、数据备份与全清、关于。
/// 从首页右上角齿轮进入（不占用底部导航槽位）。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  late final List<TextEditingController> _ratioCtrls;
  late final TextEditingController _thresholdCtrl;
  String? _error;
  bool? _lockEnabled;

  @override
  void initState() {
    super.initState();
    final ratios = ref.read(targetRatiosProvider);
    _ratioCtrls = [
      for (var i = 0; i < 4; i++)
        TextEditingController(
            text: ratios[i].toStringAsFixed(ratios[i] % 1 == 0 ? 0 : 2)),
    ];
    final t = ref.read(driftThresholdProvider);
    _thresholdCtrl =
        TextEditingController(text: t.toStringAsFixed(t % 1 == 0 ? 0 : 2));
    _loadLock();
  }

  Future<void> _loadLock() async {
    final hash =
        await ref.read(settingsRepoProvider).getString(LockGate.kPinKey);
    if (!mounted) return;
    setState(() => _lockEnabled = hash != null && hash.isNotEmpty);
  }

  Future<void> _toggleLock(bool enable) async {
    final repo = ref.read(settingsRepoProvider);
    if (enable) {
      final pin = await showDialog<String>(
        context: context,
        builder: (_) => const PinDialog(
          title: '设置应用锁密码',
          subtitle: '忘记密码将无法进入应用（数据仍在），请务必牢记',
          confirm: true,
        ),
      );
      if (pin == null) return;
      await repo.setString(LockGate.kPinKey, hashPin(pin));
      if (!mounted) return;
      setState(() => _lockEnabled = true);
      _toast('应用锁已开启，下次进入需要输入密码');
    } else {
      final saved = await repo.getString(LockGate.kPinKey) ?? '';
      if (!mounted) return;
      final pin = await showDialog<String>(
        context: context,
        builder: (_) =>
            const PinDialog(title: '输入当前密码以关闭应用锁'),
      );
      if (pin == null) return;
      if (hashPin(pin) != saved) {
        _toast('密码不正确');
        return;
      }
      await repo.setString(LockGate.kPinKey, '');
      if (!mounted) return;
      setState(() => _lockEnabled = false);
      _toast('应用锁已关闭');
    }
  }

  @override
  void dispose() {
    for (final c in _ratioCtrls) {
      c.dispose();
    }
    _thresholdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _card(
            title: '资产配置目标',
            subtitle: '四项之和须等于 100%；偏离超过阈值即在首页与配置页标红',
            children: [
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text(AssetClass.four[i].label,
                            style: const TextStyle(fontSize: 13)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _ratioCtrls[i],
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            suffixText: '%',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  const SizedBox(
                    width: 52,
                    child: Text('阈值', style: TextStyle(fontSize: 13)),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _thresholdCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        suffixText: '%',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.accent)),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
                  onPressed: _saveTargets,
                  child: const Text('保存配置参数'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            title: '凯利默认档位',
            subtitle: '计算结果中高亮「默认推荐」的档位，切换后首页/凯利页同步生效',
            children: [
              SegmentedButton<KellyTier>(
                showSelectedIcon: false,
                segments: KellyTier.values
                    .map((t) => ButtonSegment(
                        value: t, label: Text(t.label)))
                    .toList(),
                selected: {ref.watch(kellyDefaultTierProvider)},
                onSelectionChanged: (s) =>
                    ref.read(kellyDefaultTierProvider.notifier).set(s.first),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            title: '记账辅助',
            subtitle: '周期性固定收支自动补记、分类月度预算与超支提醒',
            children: [
              _actionTile(
                icon: Icons.event_repeat_outlined,
                title: '周期记账',
                subtitle: '房租、工资、定投等每月固定项目，到期自动补记一笔',
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const RecurringPage())),
              ),
              _actionTile(
                icon: Icons.speed_outlined,
                title: '分类预算',
                subtitle: '给分类设月度上限，显示本月进度并在超支时标红',
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const BudgetPage())),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            title: '安全',
            subtitle: '开启后冷启动、或退到后台超过 30 秒回到应用都需要输入密码',
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _lockEnabled ?? false,
                onChanged:
                    _lockEnabled == null ? null : (v) => _toggleLock(v),
                title: const Text('应用锁',
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  _lockEnabled == null
                      ? '读取中…'
                      : (_lockEnabled! ? '已开启 · 4–6 位数字密码' : '未开启'),
                  style:
                      const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            title: '数据备份',
            subtitle: '数据仅存本机，清除应用数据或卸载会全部丢失，建议定期复制备份',
            children: [
              _actionTile(
                icon: Icons.backup_outlined,
                title: '复制完整备份（JSON）',
                subtitle: '含账户、储蓄方式、分类、流水、凯利与调仓历史，换手机可还原',
                onTap: _exportBackup,
              ),
              _actionTile(
                icon: Icons.restore_outlined,
                title: '从剪贴板恢复备份',
                subtitle: '粘贴之前复制的 JSON 备份，覆盖当前全部数据',
                onTap: _restoreBackup,
              ),
              _actionTile(
                icon: Icons.table_chart_outlined,
                title: '复制全部流水（CSV）',
                subtitle: '一笔一行，可直接粘贴到 Excel / 表格',
                onTap: _exportTxCsv,
              ),
              _actionTile(
                icon: Icons.account_balance_wallet_outlined,
                title: '复制资产概要（文本）',
                subtitle: '账户 → 储蓄方式两级余额与四类资产合计',
                onTap: _exportSummary,
              ),
              _actionTile(
                icon: Icons.delete_forever_outlined,
                title: '清空全部流水',
                subtitle: '保留账户与储蓄方式，仅删除记账记录（不可撤销）',
                danger: true,
                onTap: _clearTransactions,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            title: '关于',
            subtitle: null,
            children: const [
              Text('永利记账 v1.0.0 · 本地优先，无需联网',
                  style: TextStyle(fontSize: 13, color: AppColors.ink)),
              SizedBox(height: 6),
              Text(
                '本应用只做记账、资产配置与仓位计算，不接入行情、不做产品推荐、不提供交易通道。'
                '凯利公式与调仓建议均为数学结果展示，不构成投资建议。',
                style: TextStyle(
                    fontSize: 12, color: AppColors.muted, height: 1.6),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card({
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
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
          Text(title,
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle,
                style: const TextStyle(
                    fontSize: 11, color: AppColors.muted, height: 1.5)),
          ],
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    final color = danger ? AppColors.accent : AppColors.ink;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: color)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.muted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  Future<void> _saveTargets() async {
    final ratios =
        _ratioCtrls.map((c) => double.tryParse(c.text.trim()) ?? -1).toList();
    final err = await ref.read(targetRatiosProvider.notifier).set(ratios);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final t = double.tryParse(_thresholdCtrl.text.trim());
    if (t == null) {
      setState(() => _error = '阈值须为数字');
      return;
    }
    final terr = await ref.read(driftThresholdProvider.notifier).set(t);
    if (terr != null) {
      setState(() => _error = terr);
      return;
    }
    setState(() => _error = null);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已保存'), duration: Duration(seconds: 1)));
  }

  Future<void> _exportTxCsv() async {
    final rows = await ref.read(txRepoProvider).all();
    if (!mounted) return;
    if (rows.isEmpty) {
      _toast('还没有流水可导出');
      return;
    }
    final accounts = await ref.read(accountsWithBalanceProvider.future);
    final categories = await ref.read(allCategoriesProvider.future);
    final csv = ExportUtil.txCsv(
      rows,
      accountNames: {for (final a in accounts) a.id: a.name},
      categoryNames: {for (final c in categories) c.id: c.name},
    );
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    _toast('已复制 ${rows.length} 行流水到剪贴板，可粘贴到表格');
  }

  Future<void> _exportSummary() async {
    final accounts = await ref.read(accountsWithBalanceProvider.future);
    final vehicles = await ref.read(allSavingVehiclesProvider.future);
    final breakdown = await ref.read(assetBreakdownProvider.future);
    final map = <String, List<SavingVehicle>>{};
    for (final v in vehicles) {
      map.putIfAbsent(v.accountId, () => []).add(v);
    }
    final text = ExportUtil.assetSummary(
        accounts: accounts, vehicles: map, breakdown: breakdown);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _toast('资产概要已复制到剪贴板');
  }

  Future<void> _exportBackup() async {
    final json = await ref.read(backupRepoProvider).exportJson();
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    _toast('完整备份已复制（${(json.length / 1024).toStringAsFixed(1)} KB），请粘贴保存好');
  }

  Future<void> _restoreBackup() async {
    final data = await Clipboard.getData('text/plain');
    final raw = data?.text?.trim() ?? '';
    if (raw.isEmpty) {
      _toast('剪贴板为空，请先复制备份内容');
      return;
    }
    final BackupSummary summary;
    try {
      summary = BackupCodec.parse(raw);
    } on FormatException catch (e) {
      _toast('无法恢复：${e.message}');
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('用备份覆盖当前数据？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('备份时间：${summary.exportedAt}',
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            Text(
              '包含 ${summary.accounts} 个账户 · ${summary.savingVehicles} 个储蓄方式 · '
              '${summary.transactions} 条流水 · ${summary.kellyRecords} 条凯利记录',
              style: const TextStyle(fontSize: 12, height: 1.6),
            ),
            const SizedBox(height: 10),
            const Text('恢复会清空当前全部账户与流水，且不可撤销。',
                style: TextStyle(fontSize: 12, color: AppColors.accent)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('覆盖恢复')),
        ],
      ),
    );
    if (ok != true) return;
    final count =
        await ref.read(backupRepoProvider).restore(summary.tables);
    await ref.read(snapshotRepoProvider).captureToday();
    _invalidateAll();
    _toast('已恢复，共 $count 条流水');
  }

  void _invalidateAll() {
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
    ref.invalidate(allCategoriesProvider);
    ref.invalidate(allSavingVehiclesProvider);
    ref.invalidate(accountsProvider);
    ref.invalidate(snapshotDiffProvider);
    ref.invalidate(snapshotTrendProvider);
  }

  Future<void> _clearTransactions() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空全部流水？'),
        content: const Text('将删除所有记账记录（含调仓记录），账户与储蓄方式保留，'
            '余额会回到初始状态。此操作不可撤销，建议先复制 CSV 备份。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('清空', style: TextStyle(color: AppColors.accent))),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(txRepoProvider).clearAll();
    _invalidateAll();
    if (!mounted) return;
    _toast('已清空全部流水');
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg), duration: const Duration(seconds: 2)));
  }
}
