import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/features/kelly/kelly_page.dart';
import 'package:yongli_accounting/models/kelly_record.dart';
import 'package:yongli_accounting/providers/providers.dart';
import 'package:yongli_accounting/utils/kelly_calc.dart';

void main() {
  testWidgets('点击历史记录复用参数并触发重算', (tester) async {
    // 预置一条 p=70% / b=3.0 的记录（对应示例 C：f* = 60%）
    final rec = KellyRecord(
      id: 'r1',
      p: 0.7,
      b: 3.0,
      fFull: 0.6,
      fHalf: 0.3,
      fThird: 0.2,
      recommended: KellyTier.half,
      baseAmount: 0,
      suggestedAmount: 0,
      happenedAt: DateTime(2026, 12, 11, 21, 0),
    );

    // KellyPage 的 body 是 ListView（懒加载）：默认 800×600 视口下
    // 历史区块在折叠线以下不会被构建。拉高视口让整页内容一次性构建。
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kellyRecordsProvider.overrideWith((ref) => Future.value([rec])),
          investableTotalProvider.overrideWith((ref) => Future.value(0)),
          netAssetProvider.overrideWith((ref) => Future.value(0)),
        ],
        child: const MaterialApp(home: KellyPage()),
      ),
    );
    await tester.pumpAndSettle();

    // 初始预填 p=55% / b=2.0 → f* = 32.50%
    expect(find.textContaining('f* = 32.50%'), findsOneWidget);
    // 历史列表中出现该记录的三档比例行
    expect(find.textContaining('半 30.00%'), findsOneWidget);

    // 点击历史记录行正文（三档比例文本），避开右侧删除按钮
    await tester.tap(find.textContaining('半 30.00%'));
    await tester.pump(); // 处理 setState（控制器监听器触发重算）

    // 复用后 p/b 变为 70% / 3.0 → f* 应为 60.00%，证明复用 + 重算生效
    expect(find.textContaining('f* = 60.00%'), findsOneWidget);
    expect(find.textContaining('32.50%'), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('已复用参数'), findsWidgets);
  });
}
