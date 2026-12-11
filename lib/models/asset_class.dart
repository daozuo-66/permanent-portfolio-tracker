/// 资产类别（四大类 + 负债）
enum AssetClass {
  equity('equity', '股票'),
  bond('bond', '债券'),
  cash('cash', '现金'),
  gold('gold', '黄金'),
  liability('liability', '负债');

  final String code;
  final String label;
  const AssetClass(this.code, this.label);

  static AssetClass fromCode(String? code) =>
      AssetClass.values.firstWhere((e) => e.code == code,
          orElse: () => AssetClass.cash);

  /// 首页环形图展示的四类（不含负债，负债单独在基数里扣除）
  static const four = [equity, bond, cash, gold];
}

/// 交易类型
enum TxType {
  expense('expense', '支出'),
  income('income', '收入'),
  transfer('transfer', '转账'),
  invest('invest', '投资'),
  adjust('adjust', '调账');

  final String code;
  final String label;
  const TxType(this.code, this.label);

  static TxType fromCode(String code) =>
      TxType.values.firstWhere((e) => e.code == code,
          orElse: () => TxType.expense);
}

/// 资金方向
enum Direction {
  input('in'),
  output('out');

  final String code;
  const Direction(this.code);
  static Direction fromCode(String code) =>
      code == 'in' ? Direction.input : Direction.output;
}

/// 账户类型
enum AccountType {
  cash('cash', '现金'),
  bank('bank', '银行卡'),
  alipay('alipay', '支付宝'),
  wechat('wechat', '微信'),
  securities('securities', '证券'),
  gold('gold', '黄金'),
  liability('liability', '负债');

  final String code;
  final String label;
  const AccountType(this.code, this.label);

  static AccountType fromCode(String code) =>
      AccountType.values.firstWhere((e) => e.code == code,
          orElse: () => AccountType.cash);
}

/// 首页资产基数
enum BaseType {
  investable('investable', '仅可投资金融资产'),
  netAsset('net_asset', '净资产');

  final String code;
  final String label;
  const BaseType(this.code, this.label);
  static BaseType fromCode(String? code) =>
      code == 'net_asset' ? BaseType.netAsset : BaseType.investable;
}
