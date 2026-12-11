import 'dart:convert';

import '../db/app_database.dart';
import '../models/rebalance_execution.dart';

/// 调仓执行记录读写（用于回溯「上次什么时候调、调了多少」）。
class RebalanceRepository {
  Future<String> insert({
    required String baseType,
    required int baseAmount,
    required double threshold,
    required Map<String, int> before,
    required Map<String, int> after,
    required List<RebalanceMove> moves,
    required List<String> txIds,
  }) async {
    final db = await AppDatabase.instance.db;
    final id = 'reb_${DateTime.now().microsecondsSinceEpoch}';
    await db.insert('rebalance_executions', {
      'id': id,
      'base_type': baseType,
      'base_amount': baseAmount,
      'threshold': threshold,
      'target_ratio': jsonEncode(after),
      'before_snapshot': jsonEncode(before),
      'plan': jsonEncode(moves.map((m) => m.toJson()).toList()),
      'executed_at': DateTime.now().toIso8601String(),
      'synced_tx_ids': jsonEncode(txIds),
    });
    return id;
  }

  Future<List<RebalanceExecution>> recent({int limit = 10}) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('rebalance_executions',
        orderBy: 'executed_at DESC', limit: limit);
    Map<String, int> parseIntMap(Object? raw) {
      if (raw is! String || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return decoded.map(
          (k, v) => MapEntry(k as String, (v as num?)?.toInt() ?? 0));
    }

    return rows.map((r) {
      final planRaw = r['plan'] as String?;
      final moves = <RebalanceMove>[];
      if (planRaw != null && planRaw.isNotEmpty) {
        final decoded = jsonDecode(planRaw);
        if (decoded is List) {
          moves.addAll(decoded
              .whereType<Map>()
              .map((m) => RebalanceMove.fromJson(
                  Map<String, dynamic>.from(m))));
        }
      }
      final idsRaw = r['synced_tx_ids'] as String?;
      final txIds = <String>[];
      if (idsRaw != null && idsRaw.isNotEmpty) {
        final decoded = jsonDecode(idsRaw);
        if (decoded is List) txIds.addAll(decoded.whereType<String>());
      }
      return RebalanceExecution(
        id: r['id'] as String,
        baseType: r['base_type'] as String? ?? '',
        baseAmount: (r['base_amount'] as int?) ?? 0,
        threshold: ((r['threshold'] as num?) ?? 0).toDouble(),
        before: parseIntMap(r['before_snapshot']),
        after: parseIntMap(r['target_ratio']),
        moves: moves,
        txIds: txIds,
        executedAt:
            DateTime.tryParse(r['executed_at'] as String? ?? '') ??
                DateTime.now(),
      );
    }).toList();
  }
}
