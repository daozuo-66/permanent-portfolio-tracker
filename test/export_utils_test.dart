import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/models/account.dart';
import 'package:yongli_accounting/models/app_transaction.dart';
import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/models/saving_vehicle.dart';
import 'package:yongli_accounting/utils/export_utils.dart';

AppTransaction tx({
  required String id,
  String? relatedId,
  required Direction direction,
  required TxType type,
  int amount = 12800,
  String? categoryId,
  String? note,
  String? peerAccountId,
}) =>
    AppTransaction(
      id: id,
      type: type,
      amount: amount,
      direction: direction,
      accountId: 'a1',
      categoryId: categoryId,
      peerAccountId: peerAccountId,
      note: note,
      happenedAt: '2026-12-12T09:30:00.000',
      createdAt: '2026-12-12T09:30:00.000',
      relatedId: relatedId,
    );

Account acct(String id, String name, int balance) => Account(
      id: id,
      name: name,
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalance: 0,
      isArchived: false,
      sortOrder: 0,
      createdAt: 'x',
      updatedAt: 'x',
      balance: balance,
    );

SavingVehicle sv(String accountId, String name, int balance,
        {bool investable = true}) =>
    SavingVehicle(
      id: 'sv_$name',
      accountId: accountId,
      name: name,
      isPreset: false,
      assetClass: AssetClass.cash,
      investable: investable,
      isDefault: false,
      isArchived: false,
      createdAt: 'x',
      updatedAt: 'x',
      balance: balance,
    );

void main() {
  test('流水 CSV：表头 + 一笔一行，双边交易只出现一次', () {
    final csv = ExportUtil.txCsv(
      [
        tx(
            id: 'o1',
            relatedId: 'r1',
            direction: Direction.output,
            type: TxType.invest,
            peerAccountId: 'a2'),
        tx(
            id: 'i1',
            relatedId: 'r1',
            direction: Direction.input,
            type: TxType.invest,
            peerAccountId: 'a1'),
        tx(
            id: 'e1',
            direction: Direction.output,
            type: TxType.expense,
            categoryId: 'c1',
            note: '午饭,加饮料'),
      ],
      accountNames: {'a1': '招商银行', 'a2': '证券账户'},
      categoryNames: {'c1': '餐饮'},
    );
    final lines = csv.trim().split('\n');
    expect(lines.first, '日期,类型,分类,账户,对手账户,方向,金额(元),备注');
    expect(lines.length, 3); // 表头 + 投资 + 支出
    expect(lines[1], contains('投资'));
    expect(lines[1], contains('招商银行'));
    expect(lines[1], contains('证券账户'));
    expect(lines[1], contains('128.00'));
    // 备注含逗号需被引号包裹
    expect(lines[2], contains('"午饭,加饮料"'));
    expect(lines[2], contains('餐饮'));
    expect(lines[2], contains('支出/转出'));
  });

  test('资产概要：账户 → 储蓄方式两级 + 四类合计', () {
    final text = ExportUtil.assetSummary(
      accounts: [acct('a1', '招商银行', 120000)],
      vehicles: {
        'a1': [
          sv('a1', '活期', 100000),
          sv('a1', '3年定期', 20000, investable: false),
        ],
      },
      breakdown: {for (final c in AssetClass.four) c.code: 30000},
    );
    expect(text, contains('资产概要'));
    expect(text, contains('【招商银行】'));
    expect(text, contains('活期：¥1,000.00'));
    expect(text, contains('3年定期：¥200.00（不计入可投资）'));
    expect(text, contains('账户合计：¥1,200.00'));
    expect(text, contains('股票：¥300.00'));
  });
}
