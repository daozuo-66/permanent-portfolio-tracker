import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 日历单元格的视觉状态（方案 4.5.1）。着色规则抽离为独立函数，便于扩展。
class DateCellStyle {
  final Color numberColor;
  final Color? amountColor; // null 表示不显示金额
  final bool showTodayCircle; // 今日墨黑圈
  final Color? bgColor; // 选中浅灰底
  final bool muted; // 非当月灰显
  final bool bold;

  const DateCellStyle({
    required this.numberColor,
    this.amountColor,
    this.showTodayCircle = false,
    this.bgColor,
    this.muted = false,
    this.bold = false,
  });
}

/// 计算某日单元格样式。
/// [income]/[expense] 为当日收支（分），null 表示无记录。
/// [isToday] [isSelected] [inCurrentMonth] 控制叠加状态。
DateCellStyle computeDateStyle({
  required int? income,
  required int? expense,
  required bool isToday,
  required bool isSelected,
  required bool inCurrentMonth,
}) {
  final hasRecord = (income != null && income > 0) ||
      (expense != null && expense > 0);
  final overspent = (expense ?? 0) - (income ?? 0) > 0;

  // 非当月：灰显，有数据则弱化显示金额
  if (!inCurrentMonth) {
    return DateCellStyle(
      numberColor: AppColors.nonMonth,
      amountColor: hasRecord ? AppColors.nonMonth : null,
      muted: true,
    );
  }

  // 数字颜色：超支优先红，否则墨黑
  Color numberColor = overspent ? AppColors.accent : AppColors.ink;
  bool bold = isToday || isSelected || overspent;

  // 金额颜色：仅支出时红色标注（主展示支出）；仅收入灰色
  Color? amountColor;
  if (hasRecord) {
    if ((expense ?? 0) > 0) {
      amountColor = AppColors.accent;
    } else {
      amountColor = AppColors.muted;
    }
  }

  Color? bgColor = isSelected ? AppColors.selectedBg : null;

  return DateCellStyle(
    numberColor: numberColor,
    amountColor: amountColor,
    showTodayCircle: isToday,
    bgColor: bgColor,
    muted: false,
    bold: bold,
  );
}
