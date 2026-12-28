import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

extension _FirstChar on String {
  String get first => characters.isNotEmpty ? characters.first : '';
}

/// 流水条目图标：纯扁平风——灰底方块 + 分类名首字（墨黑）。
/// 单色克制，支出/收入的区分由右侧金额颜色承担，图标本身不做彩色。
class CategoryIcon {
  static Widget tile({
    required String? categoryName,
    bool isOut = false, // 保留参数兼容调用方，扁平风下不使用
    double size = 36,
  }) {
    final char = (categoryName == null || categoryName.isEmpty)
        ? '？'
        : categoryName.first;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.bg2,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        char,
        style: TextStyle(
          color: AppColors.ink,
          fontSize: size * 0.38,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
