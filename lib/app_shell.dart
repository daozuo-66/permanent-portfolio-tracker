import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/providers.dart';
import '../services/smart_recognition_service.dart';
import '../theme/app_colors.dart';
import 'features/accounting/accounting_page.dart';
import 'features/accounts/accounts_page.dart';
import 'features/asset_allocation/asset_allocation_page.dart';
import 'features/home/home_page.dart';
import 'features/kelly/kelly_page.dart';

/// 应用主框架：底部导航切换首页 / 记账 / 账户 / 资产配置 / 凯利。
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;
  SmartRecognitionService? _smartService;

  @override
  void initState() {
    super.initState();
    // 加载持久化设置（基数 / 视图记忆 / 目标占比 / 阈值 / 凯利档位），不阻塞首帧
    Future.microtask(() => bootstrap(ref));
    // 挂载智能识别服务（剪贴板监听）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _smartService = SmartRecognitionService();
        _smartService!.attach(context);
      }
    });
  }

  @override
  void dispose() {
    _smartService?.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          HomePage(),
          AccountingPage(),
          AccountsPage(),
          AssetAllocationPage(),
          KellyPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.bg2,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: '首页'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined), label: '记账'),
          NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined), label: '账户'),
          NavigationDestination(
              icon: Icon(Icons.pie_chart_outline), label: '配置'),
          NavigationDestination(
              icon: Icon(Icons.calculate_outlined), label: '凯利'),
        ],
      ),
    );
  }
}
