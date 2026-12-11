import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../utils/backup_codec.dart';

/// 全量备份与还原：账户 / 储蓄方式 / 分类 / 流水 / 凯利历史 / 调仓记录 / 设置。
/// 还原为「覆盖」语义：先清空这些表，再按备份写回，快照随数据重建。
class BackupRepository {
  static const List<String> _tables = [
    'categories',
    'accounts',
    'saving_vehicles',
    'transactions',
    'kelly_records',
    'rebalance_executions',
    'app_settings',
  ];

  Future<Map<String, dynamic>> exportMap() async {
    final db = await AppDatabase.instance.db;
    final tables = <String, dynamic>{};
    for (final t in _tables) {
      tables[t] = await db.query(t);
    }
    return {
      'app': BackupCodec.appTag,
      'format': BackupCodec.formatVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': tables,
    };
  }

  Future<String> exportJson() async {
    final map = await exportMap();
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// 用备份内容覆盖现有数据，返回还原的流水条数。
  Future<int> restore(Map<String, dynamic> tables) async {
    final db = await AppDatabase.instance.db;
    List<Map<String, Object?>> rows(String t) =>
        ((tables[t] as List?) ?? const [])
            .map((e) => Map<String, Object?>.from(e as Map))
            .toList();

    await db.transaction((txn) async {
      // 先删依赖方，再删被引用方，避免外键约束报错
      await txn.delete('transactions');
      await txn.delete('saving_vehicles');
      await txn.delete('rebalance_executions');
      await txn.delete('kelly_records');
      await txn.delete('accounts');
      await txn.delete('categories');
      await txn.delete('daily_snapshots');

      for (final row in rows('categories')) {
        await txn.insert('categories', row);
      }
      for (final row in rows('accounts')) {
        await txn.insert('accounts', row);
      }
      for (final row in rows('saving_vehicles')) {
        await txn.insert('saving_vehicles', row);
      }
      for (final row in rows('transactions')) {
        await txn.insert('transactions', row);
      }
      for (final row in rows('kelly_records')) {
        await txn.insert('kelly_records', row);
      }
      for (final row in rows('rebalance_executions')) {
        await txn.insert('rebalance_executions', row);
      }
      for (final row in rows('app_settings')) {
        await txn.insert('app_settings', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    return rows('transactions').length;
  }
}
