import 'package:flutter/material.dart';

import '../services/payment_text_parser.dart';

/// 识别卡片底部弹窗。
/// 设计目标：≤ 3 秒完成确认，零打字。
/// 默认值已替用户填好（分类、标签、账户），唯一动作就是点「确认记下」。
Future<void> showRecognizeSheet(
  BuildContext context,
  ParsedPayment parsed, {
  String? categoryName,
  String? tagName,
  String? accountName,
  required VoidCallback onConfirm,
  required VoidCallback onEdit,
  required VoidCallback onIgnore,
}) async {
  final theme = Theme.of(context);
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 20,
        bottom: MediaQuery.of(ctx).padding.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题
          Row(
            children: [
              const Icon(Icons.search, size: 20),
              const SizedBox(width: 8),
              Text('识别到一笔支付',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  )),
            ],
          ),
          const SizedBox(height: 20),

          // 金额大字
          Text(
            '¥${parsed.amountYuan.toStringAsFixed(2)}',
            style: theme.textTheme.headlineLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: Colors.red[700],
            ),
          ),
          const SizedBox(height: 4),

          // 商户名
          Text(
            parsed.merchant,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),

          // 时间 + 渠道
          Text(
            '${_formatTime(parsed.time)} · ${parsed.channelName}',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
          ),
          const SizedBox(height: 20),

          // 默认分类 + 标签（用户可改）
          _InfoRow(
            label: '分类',
            value: categoryName ?? '餐饮',
            onTap: onEdit,
          ),
          _InfoRow(
            label: '标签',
            value: tagName ?? '☕咖啡',
            onTap: onEdit,
          ),
          if (accountName != null)
            _InfoRow(
              label: '账户',
              value: accountName,
              onTap: onEdit,
            ),
          const SizedBox(height: 24),

          // 三个按钮
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onIgnore();
                  },
                  child: const Text('忽略'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onEdit();
                  },
                  child: const Text('改一下'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    onConfirm();
                  },
                  child: const Text(
                    '确认记下',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _InfoRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 50,
            child: Text('$label：',
                style: TextStyle(color: Colors.grey[600], fontSize: 13)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 14)),
          ),
          GestureDetector(
            onTap: onTap,
            child: Text('[改 ▾]',
                style: TextStyle(color: Colors.grey[500], fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

String _formatTime(DateTime t) {
  final now = DateTime.now();
  final isToday = t.year == now.year && t.month == now.month && t.day == now.day;
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  if (isToday) return '今天 $hh:$mm';
  return '${t.month}-${t.day} $hh:$mm';
}
