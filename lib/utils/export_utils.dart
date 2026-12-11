import '../models/account.dart';
import '../models/app_transaction.dart';
import '../models/asset_class.dart';
import '../models/saving_vehicle.dart';
import '../utils/date_utils.dart';
import '../utils/money_utils.dart';
import 'tx_display.dart';

/// 导出工具：全部为纯函数，便于单测与复用（复制到剪贴板 / 后续落文件）。
class ExportUtil {
  static String _csv(String s) {
    final needQuote = s.contains(',') || s.contains('"') || s.contains('\n');
    final escaped = s.replaceAll('"', '""');
    return needQuote ? '"$escaped"' : escaped;
  }

  /// 流水 CSV（已按 related_id 合并双边交易，一笔一行）
  static String txCsv(
    List<AppTransaction> rows, {
    required Map<String, String> accountNames,
    required Map<String, String> categoryNames,
  }) {
    final buf = StringBuffer('日期,类型,分类,账户,对手账户,方向,金额(元),备注\n');
    for (final t in TxDisplay.mergeLogicalRows(rows)) {
      final date = DateUtil.dayKey(DateUtil.parseHappened(t.happenedAt));
      final amount = (t.amount / 100).toStringAsFixed(2);
      buf.writeln([
        date,
        t.type.label,
        _csv(categoryNames[t.categoryId] ?? ''),
        _csv(accountNames[t.accountId] ?? ''),
        _csv(accountNames[t.peerAccountId] ?? ''),
        t.direction == Direction.output ? '支出/转出' : '收入/转入',
        amount,
        _csv(t.note ?? ''),
      ].join(','));
    }
    return buf.toString();
  }

  /// 资产概要文本：账户 → 储蓄方式两级余额 + 合计
  static String assetSummary({
    required List<Account> accounts,
    required Map<String, List<SavingVehicle>> vehicles,
    required Map<String, int> breakdown,
  }) {
    final buf = StringBuffer()
      ..writeln('永利记账 · 资产概要')
      ..writeln('导出时间：${DateTime.now().toString().substring(0, 19)}')
      ..writeln('');
    var total = 0;
    for (final a in accounts.where((a) => !a.isArchived)) {
      final bal = a.balance ?? 0;
      total += bal;
      buf.writeln('【${a.name}】${a.type.label} · ${a.assetClass.label}'
          ' · 余额 ${MoneyUtil.format(bal)}');
      for (final v in vehicles[a.id] ?? const <SavingVehicle>[]) {
        if (v.isArchived) continue;
        buf.writeln('   - ${v.name}：${MoneyUtil.format(v.balance ?? 0)}'
            '${v.investable ? '' : '（不计入可投资）'}'
            '${v.annualRate == null ? '' : ' · 年化 ${v.annualRate!.toStringAsFixed(2)}%'}');
      }
    }
    buf
      ..writeln('')
      ..writeln('账户合计：${MoneyUtil.format(total)}');
    for (final c in AssetClass.four) {
      buf.writeln('${c.label}：${MoneyUtil.format(breakdown[c.code] ?? 0)}');
    }
    return buf.toString();
  }
}
