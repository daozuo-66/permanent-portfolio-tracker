import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../transaction/transaction_page.dart';
import 'calendar_view.dart';
import 'tx_list_view.dart';

/// 记账页：列表 / 日历双视图切换（记忆选择）。
class AccountingPage extends ConsumerWidget {
  const AccountingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(accountingViewProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('记账'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, size: 28),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TransactionPage()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SegmentedButton<AccountingView>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: AccountingView.list, label: Text('列表')),
                ButtonSegment(
                    value: AccountingView.calendar, label: Text('日历')),
              ],
              selected: {view},
              onSelectionChanged: (s) =>
                  ref.read(accountingViewProvider.notifier).set(s.first),
            ),
          ),
          Expanded(
            child: view == AccountingView.list
                ? const TxListView()
                : const CalendarView(),
          ),
        ],
      ),
    );
  }
}
