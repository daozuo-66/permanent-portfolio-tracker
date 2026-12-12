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

/// 账户类型分组（添加账户时先选分组，再选具体类型）
enum AccountGroup {
  cash('cash_group', '现金'),
  bank('bank_group', '银行账户'),
  wallet('wallet_group', '电子钱包'),
  credit('credit_group', '信用账户（负债）'),
  invest('invest_group', '投资理财'),
  card('card_group', '充值卡');

  final String code;
  final String label;
  const AccountGroup(this.code, this.label);

  static AccountGroup fromCode(String? code) => AccountGroup.values
      .firstWhere((g) => g.code == code, orElse: () => AccountGroup.cash);

  List<AccountType> get types =>
      AccountType.values.where((t) => t.group == this).toList();
}

/// 账户类型（细分到具体银行 / 钱包 / 理财品类）
enum AccountType {
  // 现金
  cash('cash', '人民币', AccountGroup.cash, AssetClass.cash),
  cashUsd('cash_usd', '美元', AccountGroup.cash, AssetClass.cash),
  cashJpy('cash_jpy', '日元', AccountGroup.cash, AssetClass.cash),
  cashEur('cash_eur', '欧元', AccountGroup.cash, AssetClass.cash),
  cashCustom('cash_custom', '自定义', AccountGroup.cash, AssetClass.cash),

  // 银行账户
  bank('bank', '储蓄卡', AccountGroup.bank, AssetClass.cash),
  bankIcbc('bank_icbc', '工商银行', AccountGroup.bank, AssetClass.cash),
  bankCcb('bank_ccb', '建设银行', AccountGroup.bank, AssetClass.cash),
  bankAbc('bank_abc', '农业银行', AccountGroup.bank, AssetClass.cash),
  bankBoc('bank_boc', '中国银行', AccountGroup.bank, AssetClass.cash),
  bankBocom('bank_bocom', '交通银行', AccountGroup.bank, AssetClass.cash),
  bankCmb('bank_cmb', '招商银行', AccountGroup.bank, AssetClass.cash),
  bankPsbc('bank_psbc', '邮储银行', AccountGroup.bank, AssetClass.cash),
  bankCitic('bank_citic', '中信银行', AccountGroup.bank, AssetClass.cash),
  bankCmby('bank_cmby', '民生银行', AccountGroup.bank, AssetClass.cash),
  bankSpdb('bank_spdb', '浦发银行', AccountGroup.bank, AssetClass.cash),
  bankCib('bank_cib', '兴业银行', AccountGroup.bank, AssetClass.cash),
  bankPab('bank_pab', '平安银行', AccountGroup.bank, AssetClass.cash),
  bankCustom('bank_custom', '自定义', AccountGroup.bank, AssetClass.cash),

  // 电子钱包
  wechat('wechat', '微信', AccountGroup.wallet, AssetClass.cash),
  alipay('alipay', '支付宝', AccountGroup.wallet, AssetClass.cash),
  unionpay('unionpay', '云闪付', AccountGroup.wallet, AssetClass.cash),
  qqWallet('qq_wallet', 'QQ 钱包', AccountGroup.wallet, AssetClass.cash),
  douyinWallet('douyin_wallet', '抖音钱包', AccountGroup.wallet, AssetClass.cash),
  paypal('paypal', 'PayPal', AccountGroup.wallet, AssetClass.cash),
  walletCustom('wallet_custom', '自定义', AccountGroup.wallet, AssetClass.cash),

  // 信用账户（负债）
  liability('liability', '负债', AccountGroup.credit, AssetClass.liability),
  creditCard('credit_card', '信用卡', AccountGroup.credit, AssetClass.liability),
  loan('loan', '贷款', AccountGroup.credit, AssetClass.liability),
  huabei('huabei', '蚂蚁花呗', AccountGroup.credit, AssetClass.liability),
  jiebei('jiebei', '蚂蚁借呗', AccountGroup.credit, AssetClass.liability),
  baitiao('baitiao', '京东白条', AccountGroup.credit, AssetClass.liability),
  meituanPay('meituan_pay', '美团月付', AccountGroup.credit, AssetClass.liability),
  douyinPay('douyin_pay', '抖音月付', AccountGroup.credit, AssetClass.liability),
  creditCustom(
      'credit_custom', '自定义', AccountGroup.credit, AssetClass.liability),

  // 投资理财
  securities('securities', '证券账户', AccountGroup.invest, AssetClass.equity),
  stock('stock', '股票', AccountGroup.invest, AssetClass.equity),
  fund('fund', '基金', AccountGroup.invest, AssetClass.equity),
  deposit('deposit', '存款', AccountGroup.invest, AssetClass.cash),
  bondDeposit('bond_deposit', '债券', AccountGroup.invest, AssetClass.bond),
  gold('gold', '黄金', AccountGroup.invest, AssetClass.gold),
  investCustom('invest_custom', '自定义', AccountGroup.invest, AssetClass.equity),

  // 充值卡
  transitCard('transit_card', '公交卡', AccountGroup.card, AssetClass.cash),
  membershipCard('membership_card', '会员卡', AccountGroup.card, AssetClass.cash),
  gasCard('gas_card', '加油卡', AccountGroup.card, AssetClass.cash),
  mealCard('meal_card', '饭卡', AccountGroup.card, AssetClass.cash),
  shoppingCard('shopping_card', '购物卡', AccountGroup.card, AssetClass.cash),
  cardCustom('card_custom', '自定义', AccountGroup.card, AssetClass.cash);

  final String code;
  final String label;
  final AccountGroup group;
  final AssetClass defaultAssetClass;
  const AccountType(this.code, this.label, this.group, this.defaultAssetClass);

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
