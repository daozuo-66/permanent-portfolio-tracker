import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/repositories/account_repository.dart';
import 'package:yongli_accounting/repositories/balance_repository.dart';
import 'package:yongli_accounting/repositories/budget_repository.dart';
import 'package:yongli_accounting/repositories/recurring_repository.dart';
import 'package:yongli_accounting/utils/pin_hash.dart';

/// 应用锁摘要、周期记账补记、分类预算。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final acctRepo = AccountRepository();
  final balanceRepo = BalanceRepository();
  final recurringRepo = RecurringRepository();
  final budgetRepo = BudgetRepository();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return Directory.systemTemp.createTempSync('v16_').path;
    });
  });

  test('PIN 摘要：同输入同结果、不同输入不同、格式校验', () {
    expect(hashPin('1234'), hashPin('1234'));
    expect(hashPin('1234'), isNot(hashPin('1235')));
    expect(hashPin('1234').length, 16);
    expect(isValidPin('1234'), isTrue);
    expect(isValidPin('123456'), isTrue);
    expect(isValidPin('123'), isFalse);
    expect(isValidPin('12a4'), isFalse);
  });

  test('周期记账：到期补记一笔，同月不重复，次月再补', () async {
    final acctId = await acctRepo.createAccount(
      name: '周期测试账户',
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalanceFen: 1000000,
    );
    await recurringRepo.add(
      name: '房租',
      type: TxType.expense,
      amount: 300000,
      accountId: acctId,
      dayOfMonth: 1,
    );

    // 当月补记一次，同月再次检查不重复补记
    expect(await recurringRepo.runDue(DateTime(2026, 11, 1)), 1);
    expect(await recurringRepo.runDue(DateTime(2026, 11, 20)), 0);

    final rules = await recurringRepo.all();
    expect(rules.single.lastRun, '2026-11');

    // 次月再次补记
    expect(await recurringRepo.runDue(DateTime(2026, 12, 2)), 1);
    final list = await balanceRepo.accountsWithBalance();
    final acct = list.firstWhere((a) => a.id == acctId);
    expect(acct.balance, 1000000 - 600000);
  });

  test('分类预算：设置、读取、取消', () async {
    await budgetRepo.set('cat_food', 150000);
    expect((await budgetRepo.all())['cat_food'], 150000);

    await budgetRepo.set('cat_food', 200000);
    expect((await budgetRepo.all())['cat_food'], 200000);

    await budgetRepo.remove('cat_food');
    expect((await budgetRepo.all()).containsKey('cat_food'), isFalse);
  });
}
