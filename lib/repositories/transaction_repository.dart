import '../db/app_database.dart';
import '../models/app_transaction.dart';
import '../models/asset_class.dart';
import '../utils/date_utils.dart';
import 'clipboard_repository.dart';

/// 交易流水写入与查询。余额由视图聚合派生，此处只写 transactions。
class TransactionRepository {
  static int _seq = 0;
  static String _genId() =>
      'tx_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  /// 写入一笔交易。transfer / invest 写两条（源 out + 目标 in），用 related_id 关联。
  /// [tagIds] 非空时，写入完成后绑定快捷标签（如智能识别命中商户默认标签）。
  /// 返回首条流水 id。
  Future<String> insert({
    required TxType type,
    required int amount,
    required String accountId,
    String? savingVehicleId,
    String? categoryId,
    String? peerAccountId,
    String? peerSavingVehicleId,
    required DateTime happenedAt,
    String? note,
    AssetClass? assetClass,
    String source = 'manual',
    List<String>? tagIds,
  }) async {
    final db = await AppDatabase.instance.db;
    final now = DateTime.now().toIso8601String();
    final happened = happenedAt.toIso8601String();
    final relatedId = _genId();

    // 取账户资产类别（若未显式指定）
    String? acctClass = assetClass?.code;
    if (acctClass == null) {
      final rows = await db.query('accounts',
          columns: ['asset_class'], where: 'id = ?', whereArgs: [accountId]);
      acctClass = rows.isNotEmpty ? rows.first['asset_class'] as String : null;
    }
    String? peerClass;
    if (peerAccountId != null) {
      final rows = await db.query('accounts',
          columns: ['asset_class'],
          where: 'id = ?',
          whereArgs: [peerAccountId]);
      peerClass = rows.isNotEmpty ? rows.first['asset_class'] as String : null;
    }

    Future<void> writeRow({
      required String id,
      required Direction direction,
      required String acctId,
      String? svId,
      String? peerAcctId,
      String? peerSvId,
      String? cls,
      String? catId,
    }) async {
      await db.insert('transactions', {
        'id': id,
        'type': type.code,
        'amount': amount,
        'direction': direction.code,
        'account_id': acctId,
        'saving_vehicle_id': svId,
        'category_id': catId,
        'asset_class': cls,
        'peer_account_id': peerAcctId,
        'peer_saving_vehicle_id': peerSvId,
        'note': note,
        'happened_at': happened,
        'created_at': now,
        'source': source,
        'related_id': relatedId,
      });
    }

    Future<void> bindTags(String txId) async {
      if (tagIds != null && tagIds.isNotEmpty) {
        await ClipboardRepository(db).attachTags(txId, tagIds);
      }
    }

    if (type == TxType.expense) {
      final id = _genId();
      await writeRow(
          id: id,
          direction: Direction.output,
          acctId: accountId,
          svId: savingVehicleId,
          catId: categoryId,
          cls: acctClass);
      await bindTags(id);
      return id;
    } else if (type == TxType.income) {
      final id = _genId();
      await writeRow(
          id: id,
          direction: Direction.input,
          acctId: accountId,
          svId: savingVehicleId,
          catId: categoryId,
          cls: acctClass);
      await bindTags(id);
      return id;
    } else {
      // transfer / invest：源账户出、对手账户入
      final outId = _genId();
      final inId = _genId();
      await writeRow(
          id: outId,
          direction: Direction.output,
          acctId: accountId,
          svId: savingVehicleId,
          peerAcctId: peerAccountId,
          peerSvId: peerSavingVehicleId,
          cls: acctClass,
          catId: categoryId);
      await writeRow(
          id: inId,
          direction: Direction.input,
          acctId: peerAccountId!,
          svId: peerSavingVehicleId,
          peerAcctId: accountId,
          peerSvId: savingVehicleId,
          cls: peerClass,
          catId: categoryId);
      return outId;
    }
  }

  /// 最近 N 条（按 happened_at 倒序）。transfer/invest 两条会都出现，调用方可按 related_id 去重。
  Future<List<AppTransaction>> recent({int limit = 3}) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('transactions',
        orderBy: 'happened_at DESC, created_at DESC', limit: limit);
    return rows.map(AppTransaction.fromMap).toList();
  }

  /// 余额校准：按差额写一条 adjust（调账）流水，>0 记转入、<0 记转出。
  /// 用于把账面余额对齐到真实余额，不会改动历史流水。
  Future<String?> insertAdjust({
    required String accountId,
    required int diffFen,
    String? savingVehicleId,
    String? note,
  }) async {
    if (diffFen == 0) return null;
    final db = await AppDatabase.instance.db;
    final now = DateTime.now().toIso8601String();
    final rows = await db.query('accounts',
        columns: ['asset_class'], where: 'id = ?', whereArgs: [accountId]);
    final cls = rows.isNotEmpty ? rows.first['asset_class'] as String? : null;
    final id = _genId();
    await db.insert('transactions', {
      'id': id,
      'type': TxType.adjust.code,
      'amount': diffFen.abs(),
      'direction':
          diffFen > 0 ? Direction.input.code : Direction.output.code,
      'account_id': accountId,
      'saving_vehicle_id': savingVehicleId,
      'category_id': null,
      'asset_class': cls,
      'peer_account_id': null,
      'peer_saving_vehicle_id': null,
      'note': note ?? '余额校准',
      'happened_at': DateTime.now().toIso8601String().substring(0, 10),
      'created_at': now,
      'source': 'manual',
      'related_id': null,
    });
    return id;
  }

  /// 全部流水（倒序），导出备份用。
  Future<List<AppTransaction>> all() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('transactions',
        orderBy: 'happened_at DESC, created_at DESC');
    return rows.map(AppTransaction.fromMap).toList();
  }

  /// 清空全部流水（账户 / 储蓄方式 / 分类保留），返回删除行数。
  Future<int> clearAll() async {
    final db = await AppDatabase.instance.db;
    return db.delete('transactions');
  }

  /// 某账户的全部流水（倒序，默认最近 200 条），账户明细页用。
  Future<List<AppTransaction>> byAccount(String accountId,
      {int limit = 200}) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('transactions',
        where: 'account_id = ?',
        whereArgs: [accountId],
        orderBy: 'happened_at DESC, created_at DESC',
        limit: limit);
    return rows.map(AppTransaction.fromMap).toList();
  }

  /// 取一条逻辑交易的全部行：转账/投资为「源出 + 对手入」两行，按 related_id 关联。
  Future<List<AppTransaction>> relatedRows(String txId) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('transactions',
        where: 'id = ?', whereArgs: [txId]);
    if (rows.isEmpty) return const [];
    final related = rows.first['related_id'] as String?;
    final list = related == null || related.isEmpty
        ? rows
        : await db.query('transactions',
            where: 'related_id = ?', whereArgs: [related]);
    final txs = list.map(AppTransaction.fromMap).toList();
    // 源出（out）在前，便于编辑时以源账户为基准
    txs.sort((a, b) => a.direction == b.direction
        ? 0
        : (a.direction == Direction.output ? -1 : 1));
    return txs;
  }

  /// 删除一条逻辑交易（连同 related_id 关联的对手行），返回删除行数。
  Future<int> deleteLogical(String txId) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query('transactions',
        columns: ['related_id'], where: 'id = ?', whereArgs: [txId]);
    if (rows.isEmpty) return 0;
    final related = rows.first['related_id'] as String?;
    if (related == null || related.isEmpty) {
      return db.delete('transactions', where: 'id = ?', whereArgs: [txId]);
    }
    return db.delete('transactions',
        where: 'related_id = ?', whereArgs: [related]);
  }

  /// 修改一条逻辑交易：先删除原行，再按新参数重写。
  /// 余额由视图聚合派生，重写不会留下不一致的余额。
  Future<String> replaceLogical(
    String oldTxId, {
    required TxType type,
    required int amount,
    required String accountId,
    String? savingVehicleId,
    String? categoryId,
    String? peerAccountId,
    String? peerSavingVehicleId,
    required DateTime happenedAt,
    String? note,
    AssetClass? assetClass,
    String source = 'manual',
  }) async {
    await deleteLogical(oldTxId);
    return insert(
      type: type,
      amount: amount,
      accountId: accountId,
      savingVehicleId: savingVehicleId,
      categoryId: categoryId,
      peerAccountId: peerAccountId,
      peerSavingVehicleId: peerSavingVehicleId,
      happenedAt: happenedAt,
      note: note,
      assetClass: assetClass,
      source: source,
    );
  }

  /// 某月全部流水（倒序），可选筛选账户/储蓄方式/分类
  Future<List<AppTransaction>> byMonth(DateTime month,
      {String? accountId,
      String? savingVehicleId,
      String? categoryId}) async {
    final db = await AppDatabase.instance.db;
    final mk = DateUtil.monthKey(month);
    final where = StringBuffer("happened_at LIKE ?");
    final args = <Object?>['$mk%'];
    if (accountId != null) {
      where.write(' AND account_id = ?');
      args.add(accountId);
    }
    if (savingVehicleId != null) {
      where.write(' AND saving_vehicle_id = ?');
      args.add(savingVehicleId);
    }
    if (categoryId != null) {
      where.write(' AND category_id = ?');
      args.add(categoryId);
    }
    final rows = await db.query('transactions',
        where: where.toString(),
        whereArgs: args,
        orderBy: 'happened_at DESC, created_at DESC');
    return rows.map(AppTransaction.fromMap).toList();
  }

  /// 日历月度聚合：仅 expense / income，返回 dayKey -> {income, expense}（分）
  Future<Map<String, Map<String, int>>> dailyAggregation(DateTime month,
      {String? accountId,
      String? savingVehicleId,
      String? categoryId}) async {
    final db = await AppDatabase.instance.db;
    final mk = DateUtil.monthKey(month);
    final where = StringBuffer(
        "type IN ('expense','income') AND happened_at LIKE ?");
    final args = <Object?>['$mk%'];
    if (accountId != null) {
      where.write(' AND account_id = ?');
      args.add(accountId);
    }
    if (savingVehicleId != null) {
      where.write(' AND saving_vehicle_id = ?');
      args.add(savingVehicleId);
    }
    if (categoryId != null) {
      where.write(' AND category_id = ?');
      args.add(categoryId);
    }
    final rows = await db.rawQuery('''
      SELECT substr(happened_at, 1, 10) AS day, type, SUM(amount) AS amount
      FROM transactions
      WHERE ${where.toString()}
      GROUP BY day, type
    ''', args);
    final result = <String, Map<String, int>>{};
    for (final r in rows) {
      final day = r['day'] as String;
      final t = r['type'] as String;
      final amt = (r['amount'] as int?) ?? 0;
      result.putIfAbsent(day, () => {'income': 0, 'expense': 0});
      result[day]![t] = amt;
    }
    return result;
  }
}
