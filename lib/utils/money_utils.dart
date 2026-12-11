import 'package:intl/intl.dart';

/// 金额工具：内部以「分」(int) 存储，展示格式化为「元」并千分位。
class MoneyUtil {
  static final NumberFormat _fmt = NumberFormat('#,##0.00');

  /// 分 -> 元（double），仅用于展示
  static double toYuan(int fen) => fen / 100.0;

  /// 分 -> "¥1,234.56"
  static String format(int fen) => '¥${_fmt.format(fen / 100.0)}';

  /// 带符号：收入 + / 支出 -。传 signedFen（收入为正、支出为负的净额）。
  static String formatSigned(int signedFen) {
    final sign = signedFen > 0 ? '+' : (signedFen < 0 ? '-' : '');
    return '$sign¥${_fmt.format(signedFen.abs() / 100.0)}';
  }

  /// 元(double) 字符串输入 -> 分(int)。避免浮点误差：解析字符串小数位。
  static int yuanToFen(String yuanStr) {
    final cleaned = yuanStr.replaceAll(',', '').replaceAll('¥', '').trim();
    if (cleaned.isEmpty) return 0;
    final parts = cleaned.split('.');
    final intPart = int.tryParse(parts[0]) ?? 0;
    var decimal = 0;
    if (parts.length > 1) {
      final dec = parts[1].padRight(2, '0').substring(0, 2);
      decimal = int.tryParse(dec) ?? 0;
    }
    return intPart * 100 + decimal;
  }
}
