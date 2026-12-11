/// 调仓执行记录（对应 rebalance_executions 表）
class RebalanceExecution {
  final String id;
  final String baseType;
  final int baseAmount;
  final double threshold;
  final Map<String, int> before; // 调仓前各资产类别金额（分）
  final Map<String, int> after; // 调仓后各资产类别金额（分）
  final List<RebalanceMove> moves;
  final List<String> txIds;
  final DateTime executedAt;

  const RebalanceExecution({
    required this.id,
    required this.baseType,
    required this.baseAmount,
    required this.threshold,
    required this.before,
    required this.after,
    required this.moves,
    required this.txIds,
    required this.executedAt,
  });

  int get totalInFen => moves.fold(0, (s, m) => s + m.amountFen);
}

class RebalanceMove {
  final String fromClass;
  final String toClass;
  final int amountFen;
  const RebalanceMove(this.fromClass, this.toClass, this.amountFen);

  Map<String, dynamic> toJson() =>
      {'from': fromClass, 'to': toClass, 'amount': amountFen};

  static RebalanceMove fromJson(Map<String, dynamic> m) => RebalanceMove(
        m['from'] as String? ?? '',
        m['to'] as String? ?? '',
        (m['amount'] as num?)?.toInt() ?? 0,
      );
}
