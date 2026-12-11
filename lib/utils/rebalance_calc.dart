import '../models/asset_class.dart';

/// 单类资产的调仓计算结果行。
class RebalanceRow {
  final String code; // equity / bond / cash / gold
  final int amount; // 当前金额（分）
  final double currentRatio; // 当前占比 0–1
  final double targetRatio; // 目标占比 0–1
  final double deviationPct; // 偏离百分点（当前 − 目标），如 +10.0
  final bool isDeviated; // |偏离| > 阈值
  final int targetAmount; // 目标金额（分）
  final int rebalanceFen; // 调入(正)/调出(负)金额 = 目标 − 当前

  const RebalanceRow({
    required this.code,
    required this.amount,
    required this.currentRatio,
    required this.targetRatio,
    required this.deviationPct,
    required this.isDeviated,
    required this.targetAmount,
    required this.rebalanceFen,
  });
}

/// 一笔调仓划转：从 fromClass 调出到 toClass 调入。
class RebalanceMovement {
  final String fromClass;
  final String toClass;
  final int amountFen;

  const RebalanceMovement({
    required this.fromClass,
    required this.toClass,
    required this.amountFen,
  });
}

/// 调仓方案计算结果。
class RebalanceResult {
  final int total; // 基数总额（分）
  final List<RebalanceRow> rows; // 四类，顺序同 AssetClass.four
  final bool anyDeviated;
  final int totalInFen; // 调入合计
  final int totalOutFen; // 调出合计
  final bool isBalanced; // 调入 == 调出
  final List<RebalanceMovement> movements; // 配对后的划转明细
  final Map<String, double> postRebalanceRatios; // 调仓后各类占比 0–1

  const RebalanceResult({
    required this.total,
    required this.rows,
    required this.anyDeviated,
    required this.totalInFen,
    required this.totalOutFen,
    required this.isBalanced,
    required this.movements,
    required this.postRebalanceRatios,
  });

  RebalanceRow rowOf(String code) =>
      rows.firstWhere((r) => r.code == code,
          orElse: () => rows.first);
}

/// 纯函数：根据当前四类金额、目标占比、偏离阈值计算调仓方案。
///
/// - [current]：四类 code → 金额（分），缺省按 0。
/// - [targetPercent]：四类 code → 目标占比（百分比，和应为 100）。
/// - [thresholdPercent]：偏离阈值（百分比），|当前−目标| > 阈值 即偏离。
///
/// 目标金额按「最大余数法」分摊到分，保证各类目标金额之和恰等于总额，
/// 从而调入合计恒等于调出合计（无分摊尾差）。
RebalanceResult computeRebalance(
  Map<String, int> current,
  Map<String, double> targetPercent,
  double thresholdPercent,
) {
  final codes = AssetClass.four.map((c) => c.code).toList();
  final total = codes.fold<int>(0, (s, code) => s + (current[code] ?? 0));

  // 归一化目标占比（容错：和不为 100 时按比例缩放）
  final rawSum =
      codes.fold<double>(0, (s, code) => s + (targetPercent[code] ?? 0));
  final norm = (rawSum > 0) ? rawSum : 100.0;

  // 最大余数法分摊目标金额，保证 Σ targetAmount == total
  final exacts = <String, double>{};
  final floors = <String, int>{};
  final fractions = <String, double>{};
  var floorSum = 0;
  for (final code in codes) {
    final exact = total * (targetPercent[code] ?? 0) / norm;
    exacts[code] = exact;
    final f = exact.floor();
    floors[code] = f;
    fractions[code] = exact - f;
    floorSum += f;
  }
  var remainder = total - floorSum;
  final targetAmounts = Map<String, int>.from(floors);
  if (remainder > 0) {
    final sorted = codes.toList()
      ..sort((a, b) => fractions[b]!.compareTo(fractions[a]!));
    // 按小数部分降序循环分配余数，直到分完，保证 Σ targetAmount == total
    var idx = 0;
    while (remainder > 0 && sorted.isNotEmpty) {
      final code = sorted[idx % sorted.length];
      targetAmounts[code] = targetAmounts[code]! + 1;
      remainder--;
      idx++;
    }
  }

  final rows = <RebalanceRow>[];
  var totalIn = 0;
  var totalOut = 0;
  var anyDev = false;
  final post = <String, double>{};

  for (final code in codes) {
    final amount = current[code] ?? 0;
    final currentRatio = total > 0 ? amount / total : 0.0;
    final targetRatio = total > 0 ? targetAmounts[code]! / total : 0.0;
    final deviationPct = (currentRatio - targetRatio) * 100;
    final isDev = total > 0 && deviationPct.abs() > thresholdPercent;
    final rebalance = targetAmounts[code]! - amount;
    if (rebalance > 0) {
      totalIn += rebalance;
    } else if (rebalance < 0) {
      totalOut += -rebalance;
    }
    if (isDev) anyDev = true;
    post[code] = targetRatio;
    rows.add(RebalanceRow(
      code: code,
      amount: amount,
      currentRatio: currentRatio,
      targetRatio: targetRatio,
      deviationPct: deviationPct,
      isDeviated: isDev,
      targetAmount: targetAmounts[code]!,
      rebalanceFen: rebalance,
    ));
  }

  // 贪心配对：把各类的调出（负）与调入（正）两两配对成划转明细
  final movements = <RebalanceMovement>[];
  final sources = [
    for (final r in rows)
      if (r.rebalanceFen < 0) {'code': r.code, 'left': -r.rebalanceFen},
  ];
  final targets = [
    for (final r in rows)
      if (r.rebalanceFen > 0) {'code': r.code, 'left': r.rebalanceFen},
  ];
  var si = 0;
  var ti = 0;
  while (si < sources.length && ti < targets.length) {
    final s = sources[si];
    final t = targets[ti];
    final sl = s['left'] as int;
    final tl = t['left'] as int;
    final move = sl < tl ? sl : tl;
    if (move > 0) {
      movements.add(RebalanceMovement(
        fromClass: s['code'] as String,
        toClass: t['code'] as String,
        amountFen: move,
      ));
    }
    s['left'] = sl - move;
    t['left'] = tl - move;
    if (s['left'] == 0) si++;
    if (t['left'] == 0) ti++;
  }

  return RebalanceResult(
    total: total,
    rows: rows,
    anyDeviated: anyDev,
    totalInFen: totalIn,
    totalOutFen: totalOut,
    isBalanced: totalIn == totalOut,
    movements: movements,
    postRebalanceRatios: post,
  );
}
