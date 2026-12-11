import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/repositories/account_repository.dart';
import 'package:yongli_accounting/repositories/balance_repository.dart';
import 'package:yongli_accounting/repositories/transaction_repository.dart';

/// 流水写入 / 修改 / 删除后，余额与资产聚合必须随之回滚（NFR-2）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final txRepo = TransactionRepository();
  final acctRepo = AccountRepository();
  final balanceRepo = BalanceRepository();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return Directory.systemTemp.createTempSync('txrepo_').path;
    });
  });

  setUp(() async {
    await txRepo.clearAll();
  });

  Future<int> balanceOf(String accountId) async {
    final list = await balanceRepo.accountsWithBalance();
    return list.firstWhere((a) => a.id == accountId).balance ?? 0;
  }

  test('支出写入后余额扣减，删除后余额回滚', () async {
    final acctId = await acctRepo.createAccount(
      name: '流水测试账户',
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalanceFen: 100000,
    );
    expect(await balanceOf(acctId), 100000);

    final id = await txRepo.insert(
      type: TxType.expense,
      amount: 3000,
      accountId: acctId,
      happenedAt: DateTime(2026, 12, 12),
      note: '午饭',
    );
    expect(await balanceOf(acctId), 97000);

    await txRepo.deleteLogical(id);
    expect(await balanceOf(acctId), 100000);
  });

  test('replaceLogical 改写金额后余额按新值计算', () async {
    final acctId = await acctRepo.createAccount(
      name: '改单测试账户',
      type: AccountType.cash,
      assetClass: AssetClass.cash,
      initialBalanceFen: 50000,
    );
    final id = await txRepo.insert(
      type: TxType.expense,
      amount: 2000,
      accountId: acctId,
      happenedAt: DateTime(2026, 12, 12),
    );
    expect(await balanceOf(acctId), 48000);

    await txRepo.replaceLogical(
      id,
      type: TxType.expense,
      amount: 5000,
      accountId: acctId,
      happenedAt: DateTime(2026, 12, 12),
      note: '改单后',
    );
    expect(await balanceOf(acctId), 45000);
    final all = await txRepo.all();
    expect(all.length, 1);
    expect(all.first.amount, 5000);
    expect(all.first.note, '改单后');
  });

  test('转账双腿写入两条，删除任一条都会清掉整笔', () async {
    final from = await acctRepo.createAccount(
      name: '转出账户',
      type: AccountType.cash,
      assetClass: AssetClass.cash,
      initialBalanceFen: 200000,
    );
    final to = await acctRepo.createAccount(
      name: '转入账户',
      type: AccountType.securities,
      assetClass: AssetClass.equity,
      initialBalanceFen: 0,
    );
    final outId = await txRepo.insert(
      type: TxType.transfer,
      amount: 60000,
      accountId: from,
      peerAccountId: to,
      happenedAt: DateTime(2026, 12, 12),
    );
    expect((await txRepo.all()).length, 2);
    expect(await balanceOf(from), 140000);
    expect(await balanceOf(to), 60000);

    final rows = await txRepo.relatedRows(outId);
    expect(rows.length, 2);
    expect(rows.first.direction, Direction.output);

    // 用「对手行」的 id 删除，也应连整笔一起删掉
    final peerRow = rows.firstWhere((r) => r.direction == Direction.input);
    await txRepo.deleteLogical(peerRow.id);
    expect(await txRepo.all(), isEmpty);
    expect(await balanceOf(from), 200000);
    expect(await balanceOf(to), 0);
  });

  test('clearAll 清空流水但保留账户余额回到初始值', () async {
    final acctId = await acctRepo.createAccount(
      name: '清空测试账户',
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalanceFen: 80000,
    );
    await txRepo.insert(
      type: TxType.income,
      amount: 20000,
      accountId: acctId,
      happenedAt: DateTime(2026, 12, 12),
    );
    expect(await balanceOf(acctId), 100000);

    await txRepo.clearAll();
    expect(await balanceOf(acctId), 80000);
  });

  test('删除分类：引用流水置为未分类，流水与余额保留', () async {
    final acctId = await acctRepo.createAccount(
      name: '分类删除测试账户',
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalanceFen: 100000,
    );
    final catId =
        await acctRepo.createCategory(name: '宠物', type: TxType.expense);
    await txRepo.insert(
      type: TxType.expense,
      amount: 3000,
      accountId: acctId,
      categoryId: catId,
      happenedAt: DateTime(2026, 12, 12),
    );

    expect(await acctRepo.categoryUsage(catId), 1);
    final before = await balanceOf(acctId);

    await acctRepo.deleteCategory(catId);

    expect(await acctRepo.categoryUsage(catId), 0);
    final all = await txRepo.all();
    expect(all.length, 1);
    expect(all.first.categoryId, isNull);
    expect(await balanceOf(acctId), before);
    final cats = await acctRepo.categories(TxType.expense);
    expect(cats.any((c) => c.id == catId), isFalse);
  });

  test('byAccount 只返回该账户的流水', () async {
    final a = await acctRepo.createAccount(
      name: '明细账户A',
      type: AccountType.cash,
      assetClass: AssetClass.cash,
      initialBalanceFen: 0,
    );
    final b = await acctRepo.createAccount(
      name: '明细账户B',
      type: AccountType.cash,
      assetClass: AssetClass.cash,
      initialBalanceFen: 0,
    );
    await txRepo.insert(
      type: TxType.expense,
      amount: 1000,
      accountId: a,
      happenedAt: DateTime(2026, 12, 12),
    );
    await txRepo.insert(
      type: TxType.expense,
      amount: 2000,
      accountId: b,
      happenedAt: DateTime(2026, 12, 12),
    );

    final listA = await txRepo.byAccount(a);
    expect(listA.length, 1);
    expect(listA.first.amount, 1000);
    final listB = await txRepo.byAccount(b);
    expect(listB.length, 1);
    expect(listB.first.amount, 2000);
  });
}
