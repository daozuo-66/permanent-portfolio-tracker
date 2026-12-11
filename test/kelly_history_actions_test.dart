import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/features/kelly/kelly_page.dart';
import 'package:yongli_accounting/models/kelly_record.dart';
import 'package:yongli_accounting/providers/providers.dart';
import 'package:yongli_accounting/repositories/kelly_record_repository.dart';
import 'package:yongli_accounting/utils/kelly_calc.dart';

/// 内存版仓库：widget 测试不碰真实 sqflite（fake-async 区与真实 I/O 不兼容会挂起），
/// 仅验证 UI 行为；真实 DB 行为由 kelly_record_repo_test.dart 覆盖。
class _FakeKellyRepo extends KellyRecordRepository {
  final List<KellyRecord> rows = [];

  @override
  Future<List<KellyRecord>> recent({int limit = 20}) async =>
      rows.take(limit).toList();

  @override
  Future<List<KellyRecord>> all() async => rows.toList();

  @override
  Future<void> clearAll() async => rows.clear();

  @override
  Future<void> delete(String id) async =>
      rows.removeWhere((r) => r.id == id);

  @override
  Future<void> updateNote(String id, String? note) async {
    final i = rows.indexWhere((r) => r.id == id);
    if (i >= 0) {
      final old = rows[i];
      rows[i] = KellyRecord(
        id: old.id,
        p: old.p,
        b: old.b,
        fFull: old.fFull,
        fHalf: old.fHalf,
        fThird: old.fThird,
        recommended: old.recommended,
        baseAmount: old.baseAmount,
        suggestedAmount: old.suggestedAmount,
        note: note,
        happenedAt: old.happenedAt,
      );
    }
  }
}

KellyRecord _seed(
  String id,
  double p,
  double b, {
  String? note,
  DateTime? at,
}) {
  final r = computeKelly(p: p, b: b, investableFen: 1000000);
  return KellyRecord(
    id: id,
    p: p,
    b: b,
    fFull: r.full.ratio,
    fHalf: r.half.ratio,
    fThird: r.third.ratio,
    recommended: KellyTier.half,
    baseAmount: 1000000,
    suggestedAmount: r.half.amountFen,
    note: note,
    happenedAt: at ?? DateTime(2026, 12, 11, 10, 0),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 历史区 loading 时渲染 CircularProgressIndicator（无限动画），
  /// pumpAndSettle 会永不结束。先逐帧推进直到转圈消失，再收尾 settle。
  Future<void> pumpUntilReady(WidgetTester tester) async {
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    _FakeKellyRepo? repo,
    List<KellyRecord>? overrideRecords,
  }) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (repo != null) kellyRecordRepoProvider.overrideWith((ref) => repo),
          if (overrideRecords != null)
            kellyRecordsProvider
                .overrideWith((ref) => Future.value(overrideRecords)),
          investableTotalProvider.overrideWith((ref) => Future.value(1000000)),
          netAssetProvider.overrideWith((ref) => Future.value(1000000)),
        ],
        child: const MaterialApp(home: KellyPage()),
      ),
    );
    await pumpUntilReady(tester);
  }

  testWidgets('清空全部历史：弹窗确认后列表与仓库均清空', (tester) async {
    final repo = _FakeKellyRepo()
      ..rows.addAll([_seed('a', 0.55, 2.0), _seed('b', 0.7, 3.0)]);

    await pumpApp(tester, repo: repo);
    expect(find.byIcon(Icons.delete_sweep_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await pumpUntilReady(tester);
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('清空')));
    await pumpUntilReady(tester);

    expect(find.textContaining('暂无历史记录'), findsOneWidget);
    expect(repo.rows, isEmpty);
  });

  testWidgets('编辑备注：对话框输入后列表与仓库同步更新', (tester) async {
    final repo = _FakeKellyRepo()..rows.add(_seed('a', 0.55, 2.0));

    await pumpApp(tester, repo: repo);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await pumpUntilReady(tester);
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.enterText(
      find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(TextField)),
      '建仓参考',
    );
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('保存')));
    await pumpUntilReady(tester);

    expect(find.text('建仓参考'), findsOneWidget);
    expect(repo.rows.first.note, '建仓参考');
  });

  testWidgets('筛选关键词：列表实时过滤，重置后恢复', (tester) async {
    final records = [
      _seed('a', 0.55, 2.0, note: '苹果公司'),
      _seed('b', 0.7, 3.0, note: '谷歌加仓'),
    ];
    await pumpApp(tester, overrideRecords: records);

    await tester.tap(find.byIcon(Icons.filter_list));
    await pumpUntilReady(tester);

    final kwField = find.byType(TextField).at(2);
    await tester.enterText(kwField, '苹果');
    await pumpUntilReady(tester);

    expect(find.text('苹果公司'), findsOneWidget);
    expect(find.text('谷歌加仓'), findsNothing);
    expect(find.textContaining('筛选中'), findsOneWidget);

    await tester.tap(find.text('重置筛选'));
    await pumpUntilReady(tester);
    expect(find.text('苹果公司'), findsOneWidget);
    expect(find.text('谷歌加仓'), findsOneWidget);
  });
}
