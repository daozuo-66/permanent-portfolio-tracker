import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

extension _FirstChar on String {
  String get first => characters.isNotEmpty ? characters.first : '';
}

/// 分类 → emoji 映射。替代「小圆点」占位符，让每条流水有辨识度。
/// 未命中的关键词回退到首字方块。
class CategoryIcon {
  /// 关键词（包含即命中）→ emoji
  static const Map<String, String> _keywordEmoji = {
    '餐饮': '🍜',
    '饭': '🍜',
    '餐': '🍜',
    '咖啡': '☕',
    '交通': '🚇',
    '出行': '🚇',
    '打车': '🚕',
    '地铁': '🚇',
    '购物': '🛒',
    '买': '🛒',
    '居家': '🏠',
    '房租': '🏠',
    '水电': '💡',
    '娱乐': '🎬',
    '游戏': '🎮',
    '电影': '🎬',
    '医疗': '💊',
    '药': '💊',
    '工资': '💰',
    '奖金': '🎁',
    '投资收益': '📈',
  };

  /// 取分类名对应的 emoji；未命中返回 null。
  static String? emojiFor(String? categoryName) {
    if (categoryName == null || categoryName.isEmpty) return null;
    for (final entry in _keywordEmoji.entries) {
      if (categoryName.contains(entry.key)) return entry.value;
    }
    return null;
  }

  /// 渲染条目图标：优先 emoji，否则用分类名首字的灰底方块。
  /// [isOut] 支出为红强调底，收入为墨黑底。
  static Widget tile({
    required String? categoryName,
    required bool isOut,
    double size = 36,
  }) {
    final emoji = emojiFor(categoryName);
    if (emoji != null) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.bg2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(emoji, style: TextStyle(fontSize: size * 0.5)),
      );
    }
    // 回退：首字方块
    final char = (categoryName == null || categoryName.isEmpty)
        ? '？'
        : categoryName.first;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isOut ? AppColors.accent : AppColors.ink,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        char,
        style: TextStyle(
          color: AppColors.surface,
          fontSize: size * 0.38,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
