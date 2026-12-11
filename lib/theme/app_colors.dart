import 'package:flutter/material.dart';

/// 产品色板：极简扁平，黑白灰为主，单一红色强调。
class AppColors {
  static const Color bg = Color(0xFFFAFAFA);
  static const Color bg2 = Color(0xFFF1F1F3); // 选中底 / 卡片次级
  static const Color surface = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF141414); // 墨黑主文字
  static const Color muted = Color(0xFF71717A); // 次要文字
  static const Color rule = Color(0xFFE4E4E7); // 分割线
  static const Color accent = Color(0xFFD93025); // 强调红：超支/偏离/支出
  static const Color accent2 = Color(0xFF3C4043); // 次级强调（灰黑）
  static const Color nonMonth = Color(0xFFC8C8CC); // 非当月日期
  static const Color selectedBg = Color(0xFFF1F1F3);
}

/// 四类资产的展示色（灰阶为主，仅偏离时红）
class AssetColors {
  // 正常态：灰阶区分（深→浅），不使用彩色
  static const Color equity = Color(0xFF141414);
  static const Color bond = Color(0xFF3C4043);
  static const Color cash = Color(0xFF71717A);
  static const Color gold = Color(0xFF9AA0A6);

  static Color forClass(String code) {
    switch (code) {
      case 'equity':
        return equity;
      case 'bond':
        return bond;
      case 'cash':
        return cash;
      case 'gold':
        return gold;
      default:
        return cash;
    }
  }
}
