import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/repositories/account_repository.dart';
import 'package:yongli_accounting/repositories/balance_repository.dart';

/// 账户 / 储蓄方式管理：新增、编辑、归档（含级联）与余额统计联动。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = AccountRepository();
  final balanceRepo = BalanceRepository();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return Directory.systemTemp.createTempSync('acctrepo_').path;
    });
  });

  test('新增账户自动创建默认活期 + 预设储蓄方式，默认承接初始余额', () async {
    final id = await repo.createAccount(
      name: '测试招商银行',
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalanceFen: 100000, // ¥1000
    );

    final list = await repo.savingVehicles(id);
    // 1 条默认活期 + 6 条银行类预设
    expect(list.length, 7);
    expect(list.where((s) => s.isDefault).length, 1);
    expect(list.every((s) => s.isPreset), isTrue);

    final def = await repo.defaultSavingVehicle(id);
    expect(def!.name, '默认活期');

    final withBalance = await balanceRepo.savingVehiclesWithBalance(id);
    final defWithBalance =
        withBalance.firstWhere((s) => s.isDefault);
    expect(defWithBalance.balance, 100000);
  });

  test('自定义储蓄方式可新增、编辑、归档', () async {
    final acctId = await repo.createAccount(
      name: '测试支付宝',
      type: AccountType.alipay,
      assetClass: AssetClass.cash,
      initialBalanceFen: 0,
    );
    final svId = await repo.addSavingVehicle(
      accountId: acctId,
      name: '余额宝',
      assetClass: AssetClass.cash,
      investable: true,
      annualRate: 1.8,
    );

    var custom = (await repo.savingVehicles(acctId))
        .firstWhere((s) => s.id == svId);
    expect(custom.isPreset, isFalse);
    expect(custom.annualRate, 1.8);
    expect(custom.investable, isTrue);

    await repo.updateSavingVehicle(svId, name: '余额宝Plus', investable: false);
    custom = (await repo.savingVehicles(acctId))
        .firstWhere((s) => s.id == svId);
    expect(custom.name, '余额宝Plus');
    expect(custom.investable, isFalse);

    await repo.setSavingVehicleArchived(svId, true);
    final active = await repo.savingVehicles(acctId);
    expect(active.any((s) => s.id == svId), isFalse);
    final all = await repo.savingVehicles(acctId, includeArchived: true);
    expect(all.any((s) => s.id == svId), isTrue);

    await repo.setSavingVehicleArchived(svId, false);
    expect(
        (await repo.savingVehicles(acctId)).any((s) => s.id == svId), isTrue);
  });

  test('归档账户级联归档其储蓄方式，并退出资产统计；恢复后回归', () async {
    final acctId = await repo.createAccount(
      name: '测试归档账户',
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalanceFen: 500000, // ¥5000
    );

    final before = await balanceRepo.assetBreakdown();
    expect((before[AssetClass.cash.code] ?? 0), greaterThanOrEqualTo(500000));

    await repo.setAccountArchived(acctId, true);

    final after = await balanceRepo.assetBreakdown();
    expect(
      (before[AssetClass.cash.code] ?? 0) - (after[AssetClass.cash.code] ?? 0),
      500000,
    );
    expect((await repo.accounts()).any((a) => a.id == acctId), isFalse);
    expect(await repo.savingVehicles(acctId), isEmpty);

    await repo.setAccountArchived(acctId, false);
    expect((await repo.accounts()).any((a) => a.id == acctId), isTrue);
    final restored = await balanceRepo.assetBreakdown();
    expect(restored[AssetClass.cash.code], before[AssetClass.cash.code]);
  });

  test('updateAccount 更新名称/类型/资产类别/初始余额', () async {
    final acctId = await repo.createAccount(
      name: '待改名账户',
      type: AccountType.cash,
      assetClass: AssetClass.cash,
      initialBalanceFen: 0,
    );

    await repo.updateAccount(
      acctId,
      name: '现金钱包',
      type: AccountType.wechat,
      assetClass: AssetClass.cash,
      initialBalance: 20000,
    );

    final acct = (await repo.accounts()).firstWhere((a) => a.id == acctId);
    expect(acct.name, '现金钱包');
    expect(acct.type, AccountType.wechat);
    expect(acct.initialBalance, 20000);
  });
}
