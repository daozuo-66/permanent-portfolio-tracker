import 'package:sqflite/sqflite.dart';

import '../models/asset_class.dart';

/// 首次启动的预设数据：默认账户、各账户的储蓄方式、收支分类。
class Seed {
  static int _seq = 0;
  static String _id(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  static Future<void> insert(Database db) async {
    final now = DateTime.now().toIso8601String();

    // ---- 1. 预设账户 ----
    final accounts = <Map<String, dynamic>>[
      {
        'id': _id('acct'),
        'name': '现金',
        'type': AccountType.cash.code,
        'asset_class': AssetClass.cash.code,
        'initial_balance': 50000, // ¥500
        'sort_order': 0,
      },
      {
        'id': _id('acct'),
        'name': '招商银行',
        'type': AccountType.bank.code,
        'asset_class': AssetClass.cash.code,
        'initial_balance': 1000000, // ¥10000
        'sort_order': 1,
      },
      {
        'id': _id('acct'),
        'name': '证券账户',
        'type': AccountType.securities.code,
        'asset_class': AssetClass.equity.code,
        'initial_balance': 0,
        'sort_order': 2,
      },
    ];
    for (final a in accounts) {
      a['is_archived'] = 0;
      a['created_at'] = now;
      a['updated_at'] = now;
      await db.insert('accounts', a);
    }

    // ---- 2. 每账户：默认储蓄方式 + 预设储蓄方式 ----
    final rows = await db.query('accounts', orderBy: 'sort_order');
    for (final row in rows) {
      final accountId = row['id'] as String;
      final type = AccountType.fromCode(row['type'] as String);
      final accountAsset = AssetClass.fromCode(row['asset_class'] as String?);

      // 默认储蓄方式：承接账户初始余额
      await db.insert('saving_vehicles', {
        'id': _id('sv'),
        'account_id': accountId,
        'name': '默认活期',
        'code': 'default',
        'is_preset': 1,
        'asset_class': accountAsset.code,
        'investable': 1,
        'is_default': 1,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });

      // 预设储蓄方式（按账户类型，不含默认）
      for (final p in _presetsFor(type)) {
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
    }

    // ---- 3. 预设分类 ----
    final categories = <Map<String, dynamic>>[
      for (final n in ['餐饮', '交通', '购物', '居家', '娱乐', '医疗', '其他'])
        {'name': n, 'type': TxType.expense.code},
      for (final n in ['工资', '奖金', '投资收益', '其他'])
        {'name': n, 'type': TxType.income.code},
    ];
    var order = 0;
    for (final c in categories) {
      await db.insert('categories', {
        'id': _id('cat'),
        'name': c['name'],
        'type': c['type'],
        'is_preset': 1,
        'sort_order': order++,
        'created_at': now,
      });
    }
  }

  /// 按账户类型返回预设储蓄方式（方案 8.5）。默认储蓄方式不在此列。
  static List<Map<String, dynamic>> _presetsFor(AccountType type) {
    final demand = {
      'name': '活期存款',
      'code': 'demand',
      'asset_class': AssetClass.cash.code,
      'investable': 1,
      'term_months': null,
    };
    final time3y = {
      'name': '3年定期',
      'code': 'time_3y',
      'asset_class': AssetClass.cash.code,
      'investable': 0,
      'term_months': 36,
    };
    final cd = {
      'name': '大额存单',
      'code': 'cd',
      'asset_class': AssetClass.cash.code,
      'investable': 0,
      'term_months': null,
    };
    final mmf = {
      'name': '货币基金',
      'code': 'mmf',
      'asset_class': AssetClass.cash.code,
      'investable': 1,
      'term_months': null,
    };
    final govBond = {
      'name': '储蓄国债',
      'code': 'gov_bond',
      'asset_class': AssetClass.bond.code, // 国债归债券类
      'investable': 0,
      'term_months': null,
    };
    final notice7d = {
      'name': '7天通知存款',
      'code': 'notice_7d',
      'asset_class': AssetClass.cash.code,
      'investable': 1,
      'term_months': null,
    };
    final securitiesCash = {
      'name': '证券保证金',
      'code': 'securities_cash',
      'asset_class': AssetClass.cash.code,
      'investable': 1,
      'term_months': null,
    };
    final goldEtf = {
      'name': '黄金ETF',
      'code': 'gold_etf',
      'asset_class': AssetClass.gold.code,
      'investable': 1,
      'term_months': null,
    };

    switch (type) {
      case AccountType.bank:
      case AccountType.alipay:
      case AccountType.wechat:
        return [demand, time3y, cd, mmf, govBond, notice7d];
      case AccountType.securities:
        return [securitiesCash, goldEtf];
      case AccountType.gold:
        return [goldEtf];
      case AccountType.liability:
        return [];
      case AccountType.cash:
        return [demand];
    }
  }
}
