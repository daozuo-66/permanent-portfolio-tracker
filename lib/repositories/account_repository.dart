import '../db/app_database.dart';
import '../db/preset_vehicles.dart';
import '../models/account.dart';
import '../models/asset_class.dart';
import '../models/category.dart';
import '../models/saving_vehicle.dart';

/// 账户、储蓄方式、分类的查询与新建。
class AccountRepository {
  static int _seq = 0;
  static String _id(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  Future<List<Account>> accounts({bool includeArchived = false}) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'sort_order',
    );
    return rows.map(Account.fromMap).toList();
  }

  Future<List<SavingVehicle>> savingVehicles(String accountId,
      {bool includeArchived = false}) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query(
      'saving_vehicles',
      where: includeArchived
          ? 'account_id = ?'
          : 'account_id = ? AND is_archived = 0',
      whereArgs: [accountId],
      orderBy: 'is_default DESC, is_preset DESC, name',
    );
    return rows.map(SavingVehicle.fromMap).toList();
  }

  Future<SavingVehicle?> defaultSavingVehicle(String accountId) async {
    final list = await savingVehicles(accountId);
    for (final sv in list) {
      if (sv.isDefault) return sv;
    }
    return list.isNotEmpty ? list.first : null;
  }

  Future<List<Category>> categories(TxType type) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query(
      'categories',
      where: 'type = ?',
      whereArgs: [type.code],
      orderBy: 'sort_order',
    );
    return rows.map(Category.fromMap).toList();
  }

  /// 用户自定义分类（追加到该类型末尾）。
  Future<String> createCategory({
    required String name,
    required TxType type,
  }) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery(
        'SELECT COALESCE(MAX(sort_order), 0) AS m FROM categories WHERE type = ?',
        [type.code]);
    final next = ((rows.first['m'] as int?) ?? 0) + 1;
    final id = _id('cat');
    await db.insert('categories', {
      'id': id,
      'name': name,
      'type': type.code,
      'icon': null,
      'is_preset': 0,
      'sort_order': next,
      'created_at': DateTime.now().toIso8601String(),
    });
    return id;
  }

  /// 重命名分类（预置分类也可改）。
  Future<void> renameCategory(String id, String name) async {
    final db = await AppDatabase.instance.db;
    await db.update('categories', {'name': name},
        where: 'id = ?', whereArgs: [id]);
  }

  /// 某分类下已有的流水条数（删除前提示用）。
  Future<int> categoryUsage(String categoryId) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery(
        'SELECT COUNT(*) AS c FROM transactions WHERE category_id = ?',
        [categoryId]);
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 删除分类：先把引用它的流水置为「未分类」，再删除分类本身。
  /// 流水与余额不受影响（余额由流水聚合，与分类无关）。
  Future<void> deleteCategory(String categoryId) async {
    final db = await AppDatabase.instance.db;
    await db.transaction((txn) async {
      await txn.update('transactions', {'category_id': null},
          where: 'category_id = ?', whereArgs: [categoryId]);
      await txn.delete('categories', where: 'id = ?', whereArgs: [categoryId]);
    });
  }

  /// 新建账户：自动创建默认储蓄方式（承接初始余额）+ 按类型带出预设储蓄方式。
  Future<String> createAccount({
    required String name,
    required AccountType type,
    required AssetClass assetClass,
    required int initialBalanceFen,
  }) async {
    final db = await AppDatabase.instance.db;
    final now = DateTime.now().toIso8601String();
    final accountId = _id('acct');

    await db.insert('accounts', {
      'id': accountId,
      'name': name,
      'type': type.code,
      'asset_class': assetClass.code,
      'initial_balance': initialBalanceFen,
      'is_archived': 0,
      'sort_order': 0,
      'created_at': now,
      'updated_at': now,
    });

    // 默认储蓄方式：承接账户初始余额
    await db.insert('saving_vehicles', {
      'id': _id('sv'),
      'account_id': accountId,
      'name': '默认活期',
      'code': 'default',
      'is_preset': 1,
      'asset_class': assetClass.code,
      'investable': 1,
      'is_default': 1,
      'is_archived': 0,
      'created_at': now,
      'updated_at': now,
    });

    // 预设储蓄方式
    for (final p in PresetVehicles.forType(type)) {
      await db.insert('saving_vehicles', {
        'id': _id('sv'),
        'account_id': accountId,
        'name': p['name'],
        'code': p['code'],
        'is_preset': 1,
        'asset_class': p['asset_class'],
        'investable': p['investable'],
        'is_default': 0,
        'is_archived': 0,
        'term_months': p['term_months'],
        'created_at': now,
        'updated_at': now,
      });
    }
    return accountId;
  }

  /// 编辑账户基础信息（仅更新传入的字段）。
  Future<void> updateAccount(
    String id, {
    String? name,
    AccountType? type,
    AssetClass? assetClass,
    int? initialBalance,
  }) async {
    final values = <String, Object?>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (name != null) values['name'] = name;
    if (type != null) values['type'] = type.code;
    if (assetClass != null) values['asset_class'] = assetClass.code;
    if (initialBalance != null) values['initial_balance'] = initialBalance;
    if (values.length == 1) return;
    final db = await AppDatabase.instance.db;
    await db.update('accounts', values, where: 'id = ?', whereArgs: [id]);
  }

  /// 归档/恢复账户。归档时同步归档其下所有储蓄方式，
  /// 使余额视图不再计入该账户资产；恢复时一并恢复。
  Future<void> setAccountArchived(String id, bool archived) async {
    final db = await AppDatabase.instance.db;
    final flag = archived ? 1 : 0;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.update(
        'accounts',
        {'is_archived': flag, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.update(
        'saving_vehicles',
        {'is_archived': flag, 'updated_at': now},
        where: 'account_id = ?',
        whereArgs: [id],
      );
    });
  }

  /// 删除账户及其储蓄方式与全部流水（不可恢复），返回删除的流水条数。
  Future<int> deleteAccount(String id) async {
    final db = await AppDatabase.instance.db;
    var removedTx = 0;
    await db.transaction((txn) async {
      removedTx = await txn.delete(
        'transactions',
        where: 'account_id = ? OR peer_account_id = ?',
        whereArgs: [id, id],
      );
      await txn.delete('saving_vehicles',
          where: 'account_id = ?', whereArgs: [id]);
      await txn.delete('recurring_rules',
          where: 'account_id = ? OR peer_account_id = ?',
          whereArgs: [id, id]);
      await txn.delete('accounts', where: 'id = ?', whereArgs: [id]);
    });
    return removedTx;
  }

  /// 新增自定义储蓄方式（用户主动添加，如「某某银行 3 年大额存单」）。
  Future<String> addSavingVehicle({
    required String accountId,
    required String name,
    required AssetClass assetClass,
    bool investable = true,
    double? annualRate,
    int? termMonths,
  }) async {
    final db = await AppDatabase.instance.db;
    final now = DateTime.now().toIso8601String();
    final id = _id('sv');
    await db.insert('saving_vehicles', {
      'id': id,
      'account_id': accountId,
      'name': name,
      'code': null,
      'is_preset': 0,
      'asset_class': assetClass.code,
      'annual_rate': annualRate,
      'term_months': termMonths,
      'investable': investable ? 1 : 0,
      'is_default': 0,
      'is_archived': 0,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  /// 编辑储蓄方式（仅更新传入的字段）。
  Future<void> updateSavingVehicle(
    String id, {
    String? name,
    AssetClass? assetClass,
    bool? investable,
    double? annualRate,
    int? termMonths,
  }) async {
    final values = <String, Object?>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (name != null) values['name'] = name;
    if (assetClass != null) values['asset_class'] = assetClass.code;
    if (investable != null) values['investable'] = investable ? 1 : 0;
    if (annualRate != null) values['annual_rate'] = annualRate;
    if (termMonths != null) values['term_months'] = termMonths;
    if (values.length == 1) return;
    final db = await AppDatabase.instance.db;
    await db.update('saving_vehicles', values, where: 'id = ?', whereArgs: [id]);
  }

  /// 把某储蓄方式设为账户默认（账户初始余额计入默认方式，故全账户唯一）。
  Future<void> setDefaultSavingVehicle(String accountId, String svId) async {
    final db = await AppDatabase.instance.db;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.update(
        'saving_vehicles',
        {'is_default': 0, 'updated_at': now},
        where: 'account_id = ?',
        whereArgs: [accountId],
      );
      await txn.update(
        'saving_vehicles',
        {'is_default': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [svId],
      );
    });
  }

  /// 调整账户排序（delta = -1 上移，1 下移），按当前 orderBy 重排 sort_order。
  Future<void> moveAccount(String id, int delta) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('accounts',
        columns: ['id'], where: 'is_archived = 0', orderBy: 'sort_order');
    final ids = rows.map((r) => r['id'] as String).toList();
    final at = ids.indexOf(id);
    final to = at + delta;
    if (at < 0 || to < 0 || to >= ids.length) return;
    ids.removeAt(at);
    ids.insert(to, id);
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      for (var i = 0; i < ids.length; i++) {
        await txn.update('accounts', {'sort_order': i, 'updated_at': now},
            where: 'id = ?', whereArgs: [ids[i]]);
      }
    });
  }

  /// 归档/恢复储蓄方式（已有流水的储蓄方式不做物理删除，保留历史可追溯）。
  Future<void> setSavingVehicleArchived(String id, bool archived) async {
    final db = await AppDatabase.instance.db;
    await db.update(
      'saving_vehicles',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
