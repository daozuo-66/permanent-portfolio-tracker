import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_transaction.dart';
import '../../models/asset_class.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/money_utils.dart';
import '../../widgets/asset_donut_chart.dart';
import '../../widgets/trend_sparkline.dart';
import '../settings/settings_page.dart';
import '../transaction/transaction_page.dart';

/// 首页总览：总资产（基数切换）+ 环形图 + 偏离标签 + 最近 3 条 + 快捷记账。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref.watch(baseTypeProvider);
    final breakdownAsync = ref.watch(breakdownByBaseProvider);
    final totalAsync = ref.watch(totalByBaseProvider);
    final recentAsync = ref.watch(recentTxProvider);
    final diffAsync = ref.watch(snapshotDiffProvider);
    final targets = ref.watch(targetRatiosProvider);
    final threshold = ref.watch(driftThresholdProvider); // 百分比
    final targetMap = {
      for (var i = 0; i < AssetClass.four.length; i++)
        AssetClass.four[i].code: targets[i] / 100,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('永利记账'),
        actions: [
          IconButton(
            tooltip: '设置',
            icon: const Icon(Icons.settings_outlined, color: AppColors.ink),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ).then((_) {
              ref.invalidate(snapshotDiffProvider);
              ref.invalidate(breakdownByBaseProvider);
              ref.invalidate(totalByBaseProvider);
              ref.invalidate(recentTxProvider);
            }),
          ),
          TextButton(
            onPressed: () {
              final next = base == BaseType.investable
                  ? BaseType.netAsset
                  : BaseType.investable;
              ref.read(baseTypeProvider.notifier).set(next);
            },
            child: Text(
              '切换基数 · ${base.label}',
              style: const TextStyle(color: AppColors.ink, fontSize: 13),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const TransactionPage()),
        ).then((_) {
          ref.invalidate(breakdownByBaseProvider);
          ref.invalidate(totalByBaseProvider);
          ref.invalidate(recentTxProvider);
        }),
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.surface,
        icon: const Icon(Icons.add),
        label: const Text('记一笔'),
      ),
      body: breakdownAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (breakdown) {
          final total = totalAsync.value ?? 0;
          final deviated = <String>{};
          for (final c in AssetClass.four) {
            final amount = breakdown[c.code] ?? 0;
            if (total <= 0) continue;
            final ratio = amount / total;
            if ((ratio - (targetMap[c.code] ?? 0.25)).abs() * 100 > threshold) {
              deviated.add(c.code);
            }
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              _assetCard(total, diffAsync.value),
              const SizedBox(height: 12),
              _donutCard(breakdown, total, deviated, targetMap),
              const SizedBox(height: 12),
              _trendCard(ref.watch(snapshotTrendProvider).value ?? const []),
              const SizedBox(height: 12),
              _recentCard(recentAsync),
            ],
          );
        },
      ),
    );
  }

  Widget _assetCard(int total, ({int diff, int prev})? diffData) {
    final diff = diffData?.diff;
    final diffColor = diff == null
        ? const Color(0xFF9AA0A6)
        : (diff < 0 ? AppColors.accent : const Color(0xFF9AA0A6));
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
          const Text('总资产',
              style: TextStyle(color: Color(0xFF9AA0A6), fontSize: 13)),
          const SizedBox(height: 6),
          Text(MoneyUtil.format(total),
              style: const TextStyle(
                  color: AppColors.surface,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5)),
          const SizedBox(height: 4),
          Text(_diffText(diffData),
              style: TextStyle(color: diffColor, fontSize: 12)),
        ],
      ),
    );
  }

  String _diffText(({int diff, int prev})? data) {
    if (data == null) return '较昨日 --';
    final diff = data.diff;
    final sign = diff > 0 ? '+' : (diff < 0 ? '-' : '');
    final pct = data.prev == 0
        ? null
        : (diff / data.prev) * 100;
    final pctText = pct == null
        ? ''
        : ' (${pct > 0 ? '+' : ''}${pct.toStringAsFixed(2)}%)';
    return '较昨日 $sign${MoneyUtil.format(diff.abs())}$pctText';
  }

  Widget _donutCard(Map<String, int> breakdown, int total,
      Set<String> deviated, Map<String, double> targetMap) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        children: [
          AssetDonutChart(
              breakdown: breakdown, total: total, deviatedCodes: deviated),
          const Divider(height: 24),
          ...AssetClass.four.map((c) {
            final amount = breakdown[c.code] ?? 0;
            final ratio = total > 0 ? amount / total : 0.0;
            final deviation = ratio - (targetMap[c.code] ?? 0.25);
            final isDev = deviated.contains(c.code);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          color: isDev ? AppColors.accent : AssetColors.forClass(c.code),
                          shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Text(c.label,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, color: AppColors.ink)),
                  const Spacer(),
                  Text('${(ratio * 100).toStringAsFixed(1)}%',
                      style: const TextStyle(color: AppColors.muted)),
                  const SizedBox(width: 12),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDev ? AppColors.accent : AppColors.bg2,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isDev
                          ? '偏离 ${deviation >= 0 ? '+' : ''}${(deviation * 100).toStringAsFixed(1)}%'
                          : '正常',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDev ? AppColors.surface : AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _trendCard(List<int> values) {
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
          Row(
            children: const [
              Text('资产趋势',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              SizedBox(width: 6),
              Text('最近 30 天',
                  style: TextStyle(fontSize: 11, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 10),
          TrendSparkline(values: values),
        ],
      ),
    );
  }

  Widget _recentCard(AsyncValue<List<AppTransaction>> recentAsync) {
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
          const Text('最近记录',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          recentAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Text('加载失败：$e'),
            data: (list) {
              if (list.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                      child: Text('暂无记录', style: TextStyle(color: AppColors.muted))),
                );
              }
              return Column(
                children: list.map((t) {
                  final isOut = t.direction == Direction.output;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                                color: isOut ? AppColors.accent : AppColors.ink,
                                shape: BoxShape.circle)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(t.type.label,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.ink)),
                        ),
                        Text(
                          '${isOut ? '-' : '+'}${MoneyUtil.format(t.amount).substring(1)}',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: isOut ? AppColors.accent : AppColors.ink),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
