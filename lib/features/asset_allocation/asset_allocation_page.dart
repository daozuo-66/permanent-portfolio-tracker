import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/asset_class.dart';
import '../../models/rebalance_execution.dart';
import '../../models/saving_vehicle.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/money_utils.dart';
import '../../utils/rebalance_calc.dart';

/// 资产配置页：当前/目标占比对比 + 偏离判定 + 自动调仓方案 + 一键同步记账。
class AssetAllocationPage extends ConsumerWidget {
  const AssetAllocationPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rebalanceAsync = ref.watch(rebalanceProvider);
    final base = ref.watch(baseTypeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('资产配置'),
        actions: [
          IconButton(
            tooltip: '调仓历史',
            icon: const Icon(Icons.history, color: AppColors.ink),
            onPressed: () => _showHistory(context, ref),
          ),
          IconButton(
            tooltip: '目标与阈值设置',
            icon: const Icon(Icons.tune, color: AppColors.ink),
            onPressed: () => showDialog(
              context: context,
              builder: (_) => const _SettingsDialog(),
            ),
          ),
        ],
      ),
      body: rebalanceAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (result) => _buildBody(context, ref, result, base),
      ),
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref,
      RebalanceResult result, BaseType base) {
    if (result.total <= 0) {
      return _emptyState();
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        _baseSegment(ref, base),
        const SizedBox(height: 14),
        _totalHeader(result.total, base),
        const SizedBox(height: 14),
        _barsSection(result),
        const SizedBox(height: 16),
        ...result.rows.map(
          (r) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _AssetCard(row: r),
          ),
        ),
        if (result.anyDeviated) ...[
          const SizedBox(height: 6),
          _RebalancePanel(
            result: result,
            onSync: () => _applyRebalance(context, ref, result),
          ),
        ],
      ],
    );
  }

  Widget _baseSegment(WidgetRef ref, BaseType base) {
    return SegmentedButton<BaseType>(
      showSelectedIcon: false,
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? AppColors.ink : null),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? AppColors.surface
                : AppColors.muted),
        visualDensity: VisualDensity.compact,
      ),
      segments: const [
        ButtonSegment(
            value: BaseType.investable, label: Text('仅可投资产')),
        ButtonSegment(value: BaseType.netAsset, label: Text('净资产')),
      ],
      selected: {base},
      onSelectionChanged: (s) =>
          ref.read(baseTypeProvider.notifier).set(s.first),
    );
  }

  Widget _totalHeader(int total, BaseType base) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(base.label,
            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 2),
        Text(MoneyUtil.format(total),
            style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                letterSpacing: -0.5)),
      ],
    );
  }

  Widget _barsSection(RebalanceResult result) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('当前', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const Spacer(),
              Text(
                result.anyDeviated ? '检测到偏离' : '配置正常',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: result.anyDeviated ? AppColors.accent : AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _StackedBar(
            segs: result.rows
                .map((r) => _BarSeg(
                      flex: r.amount,
                      color: r.isDeviated
                          ? AppColors.accent
                          : AssetColors.forClass(r.code),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
          const Text('目标', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          _StackedBar(
            segs: result.rows
                .map((r) => _BarSeg(
                      flex: r.targetAmount,
                      color: AssetColors.forClass(r.code),
                    ))
                .toList(),
          ),
          const SizedBox(height: 10),
          _legend(result),
        ],
      ),
    );
  }

  Widget _legend(RebalanceResult result) {
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: result.rows.map((r) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                    color: AssetColors.forClass(r.code),
                    shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text(AssetClass.fromCode(r.code).label,
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        );
      }).toList(),
    );
  }

  Widget _emptyState() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.pie_chart_outline, size: 48, color: AppColors.rule),
            SizedBox(height: 12),
            Text('暂无资产数据',
                style: TextStyle(fontSize: 15, color: AppColors.muted)),
            SizedBox(height: 4),
            Text('先去记账或添加账户，配置页会自动计算占比与偏离',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }

  /// 一键同步：把调仓方案写成 invest 双腿交易（源账户出、目标账户入）。
  Future<void> _applyRebalance(
      BuildContext context, WidgetRef ref, RebalanceResult result) async {
    final vehicles = await ref.read(representativeVehiclesProvider.future);

    // 校验每笔划转两端都有可用储蓄方式
    for (final m in result.movements) {
      if (vehicles[m.fromClass] == null || vehicles[m.toClass] == null) {
        final missing = vehicles[m.fromClass] == null
            ? AssetClass.fromCode(m.fromClass).label
            : AssetClass.fromCode(m.toClass).label;
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('缺少「$missing」类账户或储蓄方式，无法同步')),
          );
        }
        return;
      }
    }

    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('一键同步为记账记录'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('将生成以下调仓交易（每笔含出/入两条流水）：',
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
              const SizedBox(height: 10),
              ...result.movements.map((m) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '${AssetClass.fromCode(m.fromClass).label} 调出 '
                      '${MoneyUtil.format(m.amountFen)}  →  '
                      '${AssetClass.fromCode(m.toClass).label} 调入 '
                      '${MoneyUtil.format(m.amountFen)}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  )),
              const SizedBox(height: 10),
              Text(
                '调入合计 ${MoneyUtil.format(result.totalInFen)} · '
                '调出合计 ${MoneyUtil.format(result.totalOutFen)} · '
                '${result.isBalanced ? '平衡' : '不平衡'}',
                style: TextStyle(
                    fontSize: 12,
                    color: result.isBalanced ? AppColors.muted : AppColors.accent),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认写入'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    // 逐笔写入 invest 双腿交易
    final repo = ref.read(txRepoProvider);
    final now = DateTime.now();
    final txIds = <String>[];
    try {
      for (final m in result.movements) {
        final SavingVehicle from = vehicles[m.fromClass]!;
        final SavingVehicle to = vehicles[m.toClass]!;
        final id = await repo.insert(
          type: TxType.invest,
          amount: m.amountFen,
          accountId: from.accountId,
          savingVehicleId: from.id,
          peerAccountId: to.accountId,
          peerSavingVehicleId: to.id,
          happenedAt: now,
          note: '资产调仓：${AssetClass.fromCode(m.fromClass).label}→'
              '${AssetClass.fromCode(m.toClass).label}',
        );
        txIds.add(id);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('写入失败：$e')));
      }
      return;
    }

    // 刷新相关 provider
    ref.invalidate(breakdownByBaseProvider);
    ref.invalidate(totalByBaseProvider);
    ref.invalidate(assetBreakdownProvider);
    ref.invalidate(representativeVehiclesProvider);
    ref.invalidate(rebalanceProvider);
    ref.invalidate(recentTxProvider);
    ref.invalidate(accountTxsProvider);

    // 记录一次调仓执行，便于回溯
    try {
      final before = Map<String, int>.from(
          await ref.read(assetBreakdownProvider.future));
      final after = Map<String, int>.from(before);
      for (final m in result.movements) {
        after[m.fromClass] = (after[m.fromClass] ?? 0) - m.amountFen;
        after[m.toClass] = (after[m.toClass] ?? 0) + m.amountFen;
      }
      await ref.read(rebalanceRepoProvider).insert(
            baseType: ref.read(baseTypeProvider).label,
            baseAmount: before.values.fold<int>(0, (s, v) => s + v),
            threshold: ref.read(driftThresholdProvider),
            before: before,
            after: after,
            moves: result.movements
                .map((m) =>
                    RebalanceMove(m.fromClass, m.toClass, m.amountFen))
                .toList(),
            txIds: txIds,
          );
      ref.invalidate(rebalanceHistoryProvider);
    } catch (_) {
      // 历史记录失败不影响已写入的流水
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('调仓已同步为记账记录')),
      );
    }
  }

  /// 调仓历史：最近 10 次执行记录（时间 / 变动明细 / 调入合计）
  void _showHistory(BuildContext context, WidgetRef ref) {
    ref.invalidate(rebalanceHistoryProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Consumer(
        builder: (ctx, r, _) {
          final async = r.watch(rebalanceHistoryProvider);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: async.when(
                loading: () => const SizedBox(
                    height: 140,
                    child: Center(child: CircularProgressIndicator())),
                error: (e, _) => SizedBox(
                    height: 140,
                    child: Center(child: Text('加载失败：$e'))),
                data: (list) {
                  if (list.isEmpty) {
                    return const SizedBox(
                      height: 140,
                      child: Center(
                        child: Text('还没有调仓记录，同步一次调仓后这里会有历史',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                      ),
                    );
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text('调仓历史',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(width: 6),
                          Text('最近 ${list.length} 次',
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.muted)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          children: list.map((e) {
                            final t = e.executedAt;
                            final time = '${t.year}-${_two(t.month)}-${_two(t.day)} '
                                '${_two(t.hour)}:${_two(t.minute)}';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.rule),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(time,
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted)),
                                      const Spacer(),
                                      Text(
                                          '调入 ${MoneyUtil.format(e.totalInFen)}',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.ink)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ...e.moves.map((m) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 2),
                                        child: Text(
                                          '${AssetClass.fromCode(m.fromClass).label} → '
                                          '${AssetClass.fromCode(m.toClass).label}  '
                                          '${MoneyUtil.format(m.amountFen)}',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.ink),
                                        ),
                                      )),
                                  if (e.moves.isEmpty)
                                    const Text('（无明细）',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.muted)),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  String _two(int v) => v.toString().padLeft(2, '0');
}

/* ---------------- 堆叠条 ---------------- */

class _BarSeg {
  final int flex;
  final Color color;
  const _BarSeg({required this.flex, required this.color});
}

class _StackedBar extends StatelessWidget {
  final List<_BarSeg> segs;
  const _StackedBar({required this.segs});

  @override
  Widget build(BuildContext context) {
    final totalFlex = segs.fold<int>(0, (s, e) => s + e.flex);
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 14,
        child: totalFlex <= 0
            ? Container(color: AppColors.rule)
            : Row(
                children: segs
                    .where((s) => s.flex > 0)
                    .map((s) => Expanded(
                          flex: s.flex,
                          child: Container(color: s.color),
                        ))
                    .toList(),
              ),
      ),
    );
  }
}

/* ---------------- 资产卡片 ---------------- */

class _AssetCard extends StatelessWidget {
  final RebalanceRow row;
  const _AssetCard({required this.row});

  @override
  Widget build(BuildContext context) {
    final dotColor =
        row.isDeviated ? AppColors.accent : AssetColors.forClass(row.code);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(
              color: row.isDeviated ? AppColors.accent : AppColors.rule),
        ),
        child: Row(
          children: [
            if (row.isDeviated)
              Container(width: 3, color: AppColors.accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                                color: dotColor, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Text(AssetClass.fromCode(row.code).label,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink)),
                        const Spacer(),
                        Text(MoneyUtil.format(row.amount),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                                fontSize: 15)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                            '当前 ${(row.currentRatio * 100).toStringAsFixed(1)}%',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                        const SizedBox(width: 10),
                        Text(
                            '目标 ${(row.targetRatio * 100).toStringAsFixed(1)}%',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                        const Spacer(),
                        _deviationBadge(row),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _deviationBadge(RebalanceRow r) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: r.isDeviated ? AppColors.accent : AppColors.bg2,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        r.isDeviated
            ? '偏离 ${r.deviationPct >= 0 ? '+' : ''}${r.deviationPct.toStringAsFixed(1)}%'
            : '正常',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: r.isDeviated ? AppColors.surface : AppColors.muted,
        ),
      ),
    );
  }
}

/* ---------------- 调仓面板 ---------------- */

class _RebalancePanel extends StatelessWidget {
  final RebalanceResult result;
  final VoidCallback onSync;
  const _RebalancePanel({required this.result, required this.onSync});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.accent),
        ),
        child: Row(
          children: [
            Container(width: 3, color: AppColors.accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.warning_amber_rounded,
                            size: 18, color: AppColors.accent),
                        SizedBox(width: 6),
                        Text('检测到偏离 · 调仓方案',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...result.movements.map((m) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                      color: AppColors.accent,
                                      shape: BoxShape.circle)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${AssetClass.fromCode(m.fromClass).label} 调出 '
                                  '${MoneyUtil.format(m.amountFen)}  →  '
                                  '${AssetClass.fromCode(m.toClass).label} 调入 '
                                  '${MoneyUtil.format(m.amountFen)}',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        )),
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    const Text('调仓后各类占比',
                        style:
                            TextStyle(fontSize: 12, color: AppColors.muted)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: result.rows.map((r) {
                        return Text(
                          '${AssetClass.fromCode(r.code).label} ${(result.postRebalanceRatios[r.code]! * 100).toStringAsFixed(1)}%',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '调入合计 ${MoneyUtil.format(result.totalInFen)} · '
                      '调出合计 ${MoneyUtil.format(result.totalOutFen)} · '
                      '${result.isBalanced ? '调入调出平衡' : '调入调出不平衡'}',
                      style: TextStyle(
                          fontSize: 11,
                          color: result.isBalanced
                              ? AppColors.muted
                              : AppColors.accent),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: AppColors.ink,
                            foregroundColor: AppColors.surface,
                            padding: const EdgeInsets.symmetric(vertical: 12)),
                        onPressed: onSync,
                        icon: const Icon(Icons.sync, size: 18),
                        label: const Text('一键同步为记账记录'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- 设置对话框：目标占比 + 偏离阈值 ---------------- */

class _SettingsDialog extends ConsumerStatefulWidget {
  const _SettingsDialog();

  @override
  ConsumerState<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<_SettingsDialog> {
  late final List<TextEditingController> _ratioCtrls;
  late final TextEditingController _thresholdCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ratios = ref.read(targetRatiosProvider);
    _ratioCtrls = [
      for (var i = 0; i < 4; i++)
        TextEditingController(text: ratios[i].toStringAsFixed(ratios[i] % 1 == 0 ? 0 : 2)),
    ];
    final t = ref.read(driftThresholdProvider);
    _thresholdCtrl = TextEditingController(text: t.toStringAsFixed(t % 1 == 0 ? 0 : 2));
  }

  @override
  void dispose() {
    for (final c in _ratioCtrls) {
      c.dispose();
    }
    _thresholdCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ratios = _ratioCtrls
        .map((c) => double.tryParse(c.text.trim()) ?? -1)
        .toList();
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
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('配置目标与阈值'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('目标资产占比（四项之和须 = 100%）',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 8),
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
            const SizedBox(height: 4),
            const Text('偏离阈值（0% – 20%，超过即标红）',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 8),
            TextField(
              controller: _thresholdCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                suffixText: '%',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: const TextStyle(fontSize: 12, color: AppColors.accent)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          onPressed: _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
