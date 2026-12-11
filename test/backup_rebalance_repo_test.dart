import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/models/rebalance_execution.dart';
import 'package:yongli_accounting/repositories/account_repository.dart';
import 'package:yongli_accounting/repositories/backup_repository.dart';
import 'package:yongli_accounting/repositories/balance_repository.dart';
import 'package:yongli_accounting/repositories/rebalance_repository.dart';
import 'package:yongli_accounting/repositories/transaction_repository.dart';
import 'package:yongli_accounting/utils/backup_codec.dart';

/// 调账、调仓历史与全量备份还原。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final txRepo = TransactionRepository();
  final acctRepo = AccountRepository();
  final balanceRepo = BalanceRepository();
  final backupRepo = BackupRepository();
  final rebalanceRepo = RebalanceRepository();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return Directory.systemTemp.createTempSync('backup_').path;
    });
  });

  Future<int> balanceOf(String accountId) async {
    final list = await balanceRepo.accountsWithBalance();
    return list.firstWhere((a) => a.id == accountId).balance ?? 0;
  }

  test('insertAdjust：差额补记转入/转出，差额为 0 时不写', () async {
    final acctId = await acctRepo.createAccount(
      name: '校准测试账户',
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalanceFen: 100000,
    );

    await txRepo.insertAdjust(accountId: acctId, diffFen: 5000);
    expect(await balanceOf(acctId), 105000);

    await txRepo.insertAdjust(accountId: acctId, diffFen: -20000);
    expect(await balanceOf(acctId), 85000);

    expect(await txRepo.insertAdjust(accountId: acctId, diffFen: 0), isNull);
    final all = await txRepo.all();
    expect(all.every((t) => t.type == TxType.adjust), isTrue);
  });

  test('调仓记录写入后可回读明细', () async {
    await rebalanceRepo.insert(
      baseType: '可投资',
      baseAmount: 1000000,
      threshold: 5,
      before: {'equity': 600000, 'cash': 400000},
      after: {'equity': 500000, 'cash': 500000},
      moves: [const RebalanceMove('equity', 'cash', 100000)],
      txIds: ['t1', 't2'],
    );
    final list = await rebalanceRepo.recent();
    expect(list.length, 1);
    expect(list.first.moves.single.fromClass, 'equity');
    expect(list.first.moves.single.amountFen, 100000);
    expect(list.first.before['equity'], 600000);
    expect(list.first.after['cash'], 500000);
    expect(list.first.txIds.length, 2);
    expect(list.first.totalInFen, 100000);
  });

  test('完整备份导出后可原样恢复（账户 + 流水 + 余额）', () async {
    final acctId = await acctRepo.createAccount(
      name: '备份测试账户',
      type: AccountType.bank,
      assetClass: AssetClass.cash,
      initialBalanceFen: 300000,
    );
    await txRepo.insert(
      type: TxType.expense,
      amount: 12000,
      accountId: acctId,
      happenedAt: DateTime(2026, 12, 12),
      note: '备份前的一笔',
    );
    expect(await balanceOf(acctId), 288000);

    final json = await backupRepo.exportJson();
    final summary = BackupCodec.parse(json);
    expect(summary.accounts, greaterThan(0));
    expect(summary.transactions, greaterThan(0));

    // 破坏数据后再恢复
    await txRepo.clearAll();
    expect(await txRepo.all(), isEmpty);

    final restored = await backupRepo.restore(summary.tables);
    expect(restored, summary.transactions);
    expect((await txRepo.all()).length, summary.transactions);
    expect(await balanceOf(acctId), 288000);
  });
}
