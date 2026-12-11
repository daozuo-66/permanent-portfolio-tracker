/// 预设储蓄方式定义（方案 8.5），供 Seed 与 AccountRepository 复用。
library;

import '../models/asset_class.dart';

class PresetVehicles {
  static List<Map<String, dynamic>> forType(AccountType type) {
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
      'asset_class': AssetClass.bond.code,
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
