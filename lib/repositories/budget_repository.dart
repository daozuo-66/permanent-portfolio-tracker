import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';

/// 分类月度预算：每个支出分类一个金额上限（不做月度快照，按月循环使用）。
class BudgetRepository {
  Future<Map<String, int>> all() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('category_budgets');
    return {
      for (final r in rows)
        r['category_id'] as String: (r['amount'] as int?) ?? 0,
    };
  }

  Future<void> set(String categoryId, int amount) async {
    final db = await AppDatabase.instance.db;
    await db.insert(
      'category_budgets',
      {
        'category_id': categoryId,
        'amount': amount,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> remove(String categoryId) async {
    final db = await AppDatabase.instance.db;
    await db.delete('category_budgets',
        where: 'category_id = ?', whereArgs: [categoryId]);
  }
}
