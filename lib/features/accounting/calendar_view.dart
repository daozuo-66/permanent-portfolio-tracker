import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/asset_class.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/calendar_style.dart';
import '../../utils/date_utils.dart';
import '../../utils/money_utils.dart';
import '../../utils/tx_display.dart';
import '../transaction/transaction_page.dart';

/// 日历视图：月历网格 + 每日收支着色（方案 4.5.1）+ 点击有记录日展开明细 /
/// 点击空白日记账（预填日期）。
class CalendarView extends ConsumerStatefulWidget {
  const CalendarView({super.key});

  @override
  ConsumerState<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends ConsumerState<CalendarView> {
  DateTime _month = DateTime.now();
  DateTime? _selected;

  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  /// 去掉 ¥ 前缀，得到纯数字串 "1,234.56"
  String _yuan(int fen) => MoneyUtil.format(fen).substring(1);

  IconData _iconFor(TxType t) {
    switch (t) {
      case TxType.expense:
        return Icons.remove_circle_outline;
      case TxType.income:
        return Icons.add_circle_outline;
      case TxType.transfer:
        return Icons.swap_horiz;
      case TxType.invest:
        return Icons.trending_up;
      case TxType.adjust:
        return Icons.tune;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mk = DateUtil.monthKey(_month);
    final aggAsync = ref.watch(dailyAggProvider(mk));
    return Column(
      children: [
        _monthHeader(),
        aggAsync.when(
          loading: () => const Expanded(
              child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Expanded(child: Center(child: Text('加载失败：$e'))),
          data: (agg) => Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _weekdayRow(),
                  _calendarGrid(agg),
                  if (_selected != null) _dayDetail(agg, mk),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _monthHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => setState(() {
              _month = DateTime(_month.year, _month.month - 1);
              _selected = null;
            }),
          ),
          Text(DateUtil.monthTitle(_month),
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink)),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => setState(() {
              _month = DateTime(_month.year, _month.month + 1);
              _selected = null;
            }),
          ),
        ],
      ),
    );
  }

  Widget _weekdayRow() {
    return Row(
      children: _weekdays
          .map((l) => Expanded(
                child: Center(
                  child: Text(l,
                      style:
                          const TextStyle(fontSize: 12, color: AppColors.muted)),
                ),
              ))
          .toList(),
    );
  }

  Widget _calendarGrid(Map<String, Map<String, int>> agg) {
    final firstDay = DateTime(_month.year, _month.month, 1);
    final leading = firstDay.weekday - 1; // 周一起始
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final total = ((leading + daysInMonth + 6) ~/ 7) * 7;
    final today = DateTime.now();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        childAspectRatio: 0.82,
      ),
      itemCount: total,
      itemBuilder: (context, i) {
        final dayNum = i - leading + 1;
        if (dayNum < 1 || dayNum > daysInMonth) {
          return const SizedBox.shrink();
        }
        final day = DateTime(_month.year, _month.month, dayNum);
        final dk = DateUtil.dayKey(day);
        final dayAgg = agg[dk];
        final hasRecord =
            (dayAgg?['expense'] ?? 0) > 0 || (dayAgg?['income'] ?? 0) > 0;
        final style = computeDateStyle(
          income: dayAgg?['income'],
          expense: dayAgg?['expense'],
          isToday: DateUtil.isSameDay(day, today),
          isSelected:
              _selected != null && DateUtil.isSameDay(day, _selected!),
          inCurrentMonth: true,
        );
        return GestureDetector(
          onTap: () {
            if (hasRecord) {
              setState(() => _selected = day);
            } else {
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => TransactionPage(initialDate: day),
              ));
            }
          },
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: style.bgColor,
              borderRadius: BorderRadius.circular(8),
              border: style.showTodayCircle
                  ? Border.all(color: AppColors.ink, width: 1.5)
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('$dayNum',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            style.bold ? FontWeight.w700 : FontWeight.w500,
                        color: style.numberColor)),
                if (style.amountColor != null && dayAgg != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    (dayAgg['expense'] ?? 0) > 0
                        ? '-${_yuan(dayAgg['expense']!)}'
                        : '+${_yuan(dayAgg['income']!)}',
                    style: TextStyle(fontSize: 9, color: style.amountColor),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _dayDetail(Map<String, Map<String, int>> agg, String mk) {
    final dk = DateUtil.dayKey(_selected!);
    final day = agg[dk] ?? const {};
    final exp = day['expense'] ?? 0;
    final inc = day['income'] ?? 0;
    final txsAsync = ref.watch(monthTxProvider(mk));
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bg2,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${_selected!.month}月${_selected!.day}日 明细',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: AppColors.ink)),
              const Spacer(),
              Text('收 ¥${_yuan(inc)} · 支 ¥${_yuan(exp)}',
                  style:
                      const TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 8),
          txsAsync.when(
            loading: () => const SizedBox(height: 20),
            error: (e, _) => Text('$e'),
            data: (txs) {
              final dayTxs = TxDisplay.mergeLogicalRows(txs)
                  .where((t) => DateUtil.isSameDay(
                      DateUtil.parseHappened(t.happenedAt), _selected!))
                  .toList();
              if (dayTxs.isEmpty) {
                return const Text('无流水明细',
                    style: TextStyle(fontSize: 12, color: AppColors.muted));
              }
              return Column(
                children: dayTxs.map((t) {
                  final isOut = t.direction == Direction.output;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Icon(_iconFor(t.type),
                            size: 16, color: AppColors.muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(t.type.label,
                              style: const TextStyle(
                                  fontSize: 13, color: AppColors.ink)),
                        ),
                        Text(
                          '${isOut ? '-' : '+'}¥${_yuan(t.amount)}',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isOut ? AppColors.accent : AppColors.ink),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
