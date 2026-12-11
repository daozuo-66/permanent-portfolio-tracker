import '../models/app_transaction.dart';
import '../models/asset_class.dart';

/// 流水展示工具：同一笔逻辑交易（转账/投资）在库里是两行，
/// 展示时必须按 related_id 合并成一条，否则会重复出现。
class TxDisplay {
  /// 合并同一 related_id 的行，代表行优先取「源出（out）」那一行，
  /// 以它作为金额与方向基准；顺序沿用传入顺序。
  static List<AppTransaction> mergeLogicalRows(List<AppTransaction> rows) {
    final index = <String, int>{};
    final out = <AppTransaction>[];
    for (final r in rows) {
      final key = (r.relatedId == null || r.relatedId!.isEmpty)
          ? r.id
          : r.relatedId!;
      final at = index[key];
      if (at == null) {
        index[key] = out.length;
        out.add(r);
      } else if (out[at].direction == Direction.input &&
          r.direction == Direction.output) {
        out[at] = r;
      }
    }
    return out;
  }

  /// 带符号金额（分）：out 为负，in 为正。
  static int signedFen(AppTransaction t) =>
      t.direction == Direction.output ? -t.amount : t.amount;

  /// 是否为「双边」交易（转账/投资），展示时需带对手账户。
  static bool isDoubleLeg(AppTransaction t) =>
      (t.type == TxType.transfer || t.type == TxType.invest) &&
      t.peerAccountId != null;
}
