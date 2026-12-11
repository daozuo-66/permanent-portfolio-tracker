import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/features/accounts/accounts_page.dart';
import 'package:yongli_accounting/models/account.dart';
import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/models/saving_vehicle.dart';
import 'package:yongli_accounting/providers/providers.dart';

/// 账户管理页 UI 链路：列表渲染、展开储蓄方式、打开新增弹窗。
void main() {
  Account acct({
    String id = 'a1',
    String name = '招商银行',
    int balance = 100000,
    bool archived = false,
  }) =>
      Account(
        id: id,
        name: name,
        type: AccountType.bank,
        assetClass: AssetClass.cash,
        initialBalance: 0,
        isArchived: archived,
        sortOrder: 0,
        createdAt: '2026-12-12T00:00:00.000',
        updatedAt: '2026-12-12T00:00:00.000',
        balance: balance,
      );

  SavingVehicle sv({
    required String id,
    required String accountId,
    required String name,
    bool isDefault = false,
    int balance = 0,
  }) =>
      SavingVehicle(
        id: id,
        accountId: accountId,
        name: name,
        isPreset: isDefault,
        assetClass: AssetClass.cash,
        investable: true,
        isDefault: isDefault,
        isArchived: false,
        createdAt: '2026-12-12T00:00:00.000',
        updatedAt: '2026-12-12T00:00:00.000',
        balance: balance,
      );

  Widget wrap(List<Account> accounts, Map<String, List<SavingVehicle>> vehicles) {
    return ProviderScope(
      overrides: [
        accountsWithBalanceProvider
            .overrideWith((ref) => Future.value(accounts)),
        savingVehiclesWithBalanceProvider.overrideWith(
            (ref, accountId) => Future.value(vehicles[accountId] ?? const [])),
      ],
      child: const MaterialApp(home: AccountsPage()),
    );
  }

  testWidgets('账户列表展示名称、类型与余额合计', (tester) async {
    await tester.pumpWidget(wrap([
      acct(),
      acct(id: 'a2', name: '证券账户', balance: 500000),
    ], {}));
    await tester.pumpAndSettle();

    expect(find.text('账户资产合计'), findsOneWidget);
    expect(find.text('招商银行'), findsOneWidget);
    expect(find.text('证券账户'), findsOneWidget);
    expect(find.text('¥6,000.00'), findsOneWidget); // 合计
  });

  testWidgets('点击账户展开储蓄方式，并显示添加入口', (tester) async {
    await tester.pumpWidget(wrap([
      acct(),
    ], {
      'a1': [
        sv(id: 'sv0', accountId: 'a1', name: '默认活期', isDefault: true),
        sv(id: 'sv1', accountId: 'a1', name: '3年定期'),
      ],
    }));
    await tester.pumpAndSettle();

    expect(find.text('默认活期'), findsNothing);

    await tester.tap(find.text('招商银行'));
    await tester.pumpAndSettle();

    expect(find.text('默认活期'), findsOneWidget);
    expect(find.text('3年定期'), findsOneWidget);
    expect(find.text('添加储蓄方式'), findsOneWidget);
    // 默认储蓄方式带「承接初始余额」说明
    expect(find.textContaining('默认承接初始余额'), findsOneWidget);
  });

  testWidgets('点击添加储蓄方式弹出表单', (tester) async {
    await tester.pumpWidget(wrap([
      acct(),
    ], {
      'a1': [sv(id: 'sv0', accountId: 'a1', name: '默认活期', isDefault: true)],
    }));
    await tester.pumpAndSettle();

    await tester.tap(find.text('招商银行'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('添加储蓄方式'));
    await tester.pumpAndSettle();

    expect(find.text('储蓄方式名称'), findsOneWidget);
    expect(find.text('计入可投资资金'), findsOneWidget);
  });

  testWidgets('点击新增账户弹出账户表单', (tester) async {
    await tester.pumpWidget(wrap([acct()], {}));
    await tester.pumpAndSettle();

    await tester.tap(find.text('新增账户').last);
    await tester.pumpAndSettle();

    expect(find.text('账户名称'), findsOneWidget);
    expect(find.text('初始余额（元）'), findsOneWidget);
  });
}
