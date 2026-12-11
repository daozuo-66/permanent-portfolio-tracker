// 凯利公式计算：单笔投资最优仓位比例。
// f* = (b · p − q) / b，其中 q = 1 − p
// - p = 预期胜率（0–1）
// - b = 预期盈亏比（净赔率，> 0）
// - f* = 建议仓位比例（0–1，对应 0%–100%）

/// 凯利档位
enum KellyTier { full, half, third }

extension KellyTierX on KellyTier {
  String get label {
    switch (this) {
      case KellyTier.full:
        return '全凯利';
      case KellyTier.half:
        return '半凯利';
      case KellyTier.third:
        return '1/3 凯利';
    }
  }

  /// 档位除数：全凯利 1，半凯利 2，1/3 凯利 3
  int get divisor {
    switch (this) {
      case KellyTier.full:
        return 1;
      case KellyTier.half:
        return 2;
      case KellyTier.third:
        return 3;
    }
  }
}

/// 单档计算结果
class KellyTierResult {
  final KellyTier tier;
  final double ratio; // 仓位比例 0–1（负数期望时为 0）
  final int amountFen; // 建议仓位金额（分），= 可投资金额 × ratio
  final bool leverageNeeded; // ratio > 1（即 > 100%）需加杠杆
  final String note; // 档位说明

  const KellyTierResult({
    required this.tier,
    required this.ratio,
    required this.amountFen,
    required this.leverageNeeded,
    required this.note,
  });
}

/// 凯利计算完整结果
class KellyResult {
  final double p; // 胜率 0–1
  final double b; // 盈亏比 > 0
  final double fStar; // 全凯利 f*（未 clamp，可能为负）
  final List<KellyTierResult> tiers; // [全凯利, 半凯利, 1/3 凯利]
  final bool negativeExpectation; // f* ≤ 0，不建议建仓
  final int investableFen; // 可投资金额（分）
  final String? warning; // 极端输入提示（p=0 / p=1 等）

  const KellyResult({
    required this.p,
    required this.b,
    required this.fStar,
    required this.tiers,
    required this.negativeExpectation,
    required this.investableFen,
    this.warning,
  });

  KellyTierResult get full => tiers[0];
  KellyTierResult get half => tiers[1];
  KellyTierResult get third => tiers[2];
}

/// 校验输入，返回错误文案（合法返回 null）。
/// - p 必须在 [0, 1]（即 0%–100%）
/// - b 必须 > 0
String? kellyInputError(double? p, double? b) {
  if (p == null || p.isNaN) return '请输入胜率';
  if (p < 0 || p > 1) return '胜率需在 0% – 100% 之间';
  if (b == null || b.isNaN) return '请输入盈亏比';
  if (b <= 0) return '盈亏比必须大于 0';
  return null;
}

/// 纯函数：计算凯利三档仓位。
///
/// 调用方须先用 [kellyInputError] 校验输入；本函数对已校验的 p∈[0,1]、b>0 计算。
/// 内部对极端值（p=0 / p=1）做提示，对负期望（f* ≤ 0）三档归零。
KellyResult computeKelly({
  required double p,
  required double b,
  required int investableFen,
}) {
  final q = 1 - p;
  final fStar = b > 0 ? (b * p - q) / b : 0.0;
  final negative = fStar <= 0;

  String? warning;
  if (p == 0) {
    warning = '胜率为 0，无正期望，不建仓';
  } else if (p == 1) {
    warning = 'p=1 为理论极端值，现实中不存在确定事件，请重新评估';
  }

  final tiers = <KellyTierResult>[];
  for (final tier in KellyTier.values) {
    final raw = negative ? 0.0 : fStar / tier.divisor;
    // 仓位比例不低于 0；> 1 标记需杠杆（理论上 p∈[0,1] 时 f* ≤ 1，此为防御）
    final ratio = raw < 0 ? 0.0 : raw;
    final leverage = ratio > 1.0;
    final amount = (investableFen * ratio).round();
    tiers.add(KellyTierResult(
      tier: tier,
      ratio: ratio,
      amountFen: amount,
      leverageNeeded: leverage,
      note: _noteFor(tier, leverage, negative),
    ));
  }

  return KellyResult(
    p: p,
    b: b,
    fStar: fStar,
    tiers: tiers,
    negativeExpectation: negative,
    investableFen: investableFen,
    warning: warning,
  );
}

String _noteFor(KellyTier tier, bool leverage, bool negative) {
  if (negative) return '负期望，不建仓';
  if (leverage) return '需杠杆 · 高风险';
  switch (tier) {
    case KellyTier.full:
      return '理论最优，但对参数误差敏感';
    case KellyTier.half:
      return '默认推荐，稳健折中';
    case KellyTier.third:
      return '最保守，适合高不确定场景';
  }
}

/// 比例转百分比字符串，如 0.1625 → "16.25%"
String ratioToPercent(double ratio) =>
    '${(ratio * 100).toStringAsFixed(2)}%';
