import 'package:flutter/material.dart';

import 'app_shell.dart';
import 'features/lock/lock_gate.dart';
import 'theme/app_theme.dart';

class YongliApp extends StatelessWidget {
  const YongliApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '永利记账',
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      home: const LockGate(child: AppShell()),
    );
  }
}
