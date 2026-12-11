import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/money_utils.dart';

/// 资产趋势迷你折线：只画走势与首末值，不引入图表库依赖。
class TrendSparkline extends StatelessWidget {
  final List<int> values; // 分，按时间升序
  final double height;

  const TrendSparkline({super.key, required this.values, this.height = 72});

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            values.isEmpty ? '暂无快照数据' : '至少需要两天的快照才能看趋势',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ),
      );
    }
    final first = values.first;
    final last = values.last;
    final diff = last - first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _SparkPainter(values),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('${values.length} 天前 ${MoneyUtil.format(first)}',
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            const Spacer(),
            Text(
              '${diff >= 0 ? '+' : '-'}${MoneyUtil.format(diff.abs())}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: diff < 0 ? AppColors.accent : AppColors.ink,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SparkPainter extends CustomPainter {
  final List<int> values;
  _SparkPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final range = (max - min) == 0 ? 1 : (max - min);
    final dx = size.width / (values.length - 1);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = dx * i;
      final y = size.height -
          8 -
          (values[i] - min) / range * (size.height - 16);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );
    // 末点标记
    final lastX = dx * (values.length - 1);
    final lastY = size.height -
        8 -
        (values.last - min) / range * (size.height - 16);
    canvas.drawCircle(
        Offset(lastX, lastY), 2.6, Paint()..color = AppColors.ink);
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) => old.values != values;
}
