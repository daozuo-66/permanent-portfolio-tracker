import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_colors.dart';

/// 金额渲染组件：「元」与「角分」分字号，让数字有货币重量感。
/// 例：¥**12,345**.67（整数部分大而粗，角分小一档）。
class MoneyText extends StatelessWidget {
  /// 金额（分）
  final int fen;

  /// 前缀符号（如 '-' '+'），默认无
  final String prefix;

  /// 主字号（整数元部分）
  final double mainSize;

  /// 角分字号（默认 mainSize 的 0.6 倍）
  final double? centsSize;

  /// 颜色（默认墨黑）
  final Color color;

  /// 是否带 ¥ 符号
  final bool withSymbol;

  const MoneyText(
    this.fen, {
    super.key,
    this.prefix = '',
    this.mainSize = 34,
    this.centsSize,
    this.color = AppColors.ink,
    this.withSymbol = true,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.00');
    final str = fmt.format(fen / 100.0); // 12,345.67
    final dotIdx = str.indexOf('.');
    final intPart = dotIdx >= 0 ? str.substring(0, dotIdx) : str;
    final cents = dotIdx >= 0 ? str.substring(dotIdx) : ''; // .67

    final cs = centsSize ?? mainSize * 0.62;
    return Text.rich(
      TextSpan(
        children: [
          if (prefix.isNotEmpty)
            TextSpan(
              text: prefix,
              style: TextStyle(
                  color: color,
                  fontSize: mainSize,
                  fontWeight: FontWeight.w800),
            ),
          if (withSymbol)
            TextSpan(
              text: '¥',
              style: TextStyle(
                  color: color,
                  fontSize: cs,
                  fontWeight: FontWeight.w600),
            ),
          TextSpan(
            text: intPart,
            style: TextStyle(
                color: color,
                fontSize: mainSize,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5),
          ),
          TextSpan(
            text: cents,
            style: TextStyle(
                color: color,
                fontSize: cs,
                fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
