import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../utils/money_utils.dart';

/// 四类资产占比环形图。中心显示基数总额；偏离类用红色，其余灰阶。
class AssetDonutChart extends StatelessWidget {
  final Map<String, int> breakdown; // code -> 金额（分）
  final int total; // 基数总额（分）
  final Set<String> deviatedCodes; // 偏离超阈值的类别

  const AssetDonutChart({
    super.key,
    required this.breakdown,
    required this.total,
    required this.deviatedCodes,
  });

  @override
  Widget build(BuildContext context) {
    final sections = <PieChartSectionData>[];
    for (final code in ['equity', 'bond', 'cash', 'gold']) {
      final amount = breakdown[code] ?? 0;
      final isDeviated = deviatedCodes.contains(code);
      sections.add(PieChartSectionData(
        value: amount.toDouble(),
        color: isDeviated ? AppColors.accent : AssetColors.forClass(code),
        radius: 46,
        showTitle: false,
      ));
    }

    return SizedBox(
      height: 200,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sections: sections,
              sectionsSpace: 2,
              centerSpaceRadius: 62,
              startDegreeOffset: -90,
              pieTouchData: PieTouchData(enabled: false),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('总资产',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 2),
              Text(
                MoneyUtil.format(total),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
