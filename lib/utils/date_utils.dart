import 'package:intl/intl.dart';

/// 日期工具：统一 dayKey / monthKey 口径，使用设备本地时区。
class DateUtil {
  static final DateFormat _dayFmt = DateFormat('yyyy-MM-dd');
  static final DateFormat _monthFmt = DateFormat('yyyy-MM');
  static final DateFormat _displayFmt = DateFormat('M月d日');
  static final DateFormat _monthTitleFmt = DateFormat('yyyy年M月');

  /// YYYY-MM-DD
  static String dayKey(DateTime date) => _dayFmt.format(date);

  /// YYYY-MM
  static String monthKey(DateTime date) => _monthFmt.format(date);

  static DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool isSameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  static String displayDay(DateTime d) => _displayFmt.format(d);

  static String monthTitle(DateTime d) => _monthTitleFmt.format(d);

  /// 解析 happened_at (ISO8601 字符串) 为本地 DateTime
  static DateTime parseHappened(String iso) => DateTime.parse(iso).toLocal();
}
