import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:yongli_accounting/repositories/kelly_record_repository.dart';
import 'package:yongli_accounting/utils/kelly_calc.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = KellyRecordRepository();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // 每次测试进程用独立临时目录建库，避免 Windows 下旧进程残留文件锁
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return Directory.systemTemp.createTempSync('kellyrepo_').path;
    });
  });

  setUp(() async {
    await repo.clearAll();
  });

  test('insert 写入后 recent 能读到，all 返回全部', () async {
    final id = await repo.insert(
      p: 0.55,
      b: 2.0,
      result: computeKelly(p: 0.55, b: 2.0, investableFen: 1000000),
      recommended: KellyTier.half,
      baseAmount: 1000000,
      note: '建仓参考',
    );
    expect(id, isNotEmpty);

    final recent = await repo.recent();
    expect(recent.length, 1);
    expect(recent.first.note, '建仓参考');
    expect(recent.first.p, 0.55);

    expect((await repo.all()).length, 1);
  });

  test('updateNote 更新备注，传 null 清除备注', () async {
    final id = await repo.insert(
      p: 0.55,
      b: 2.0,
      result: computeKelly(p: 0.55, b: 2.0, investableFen: 1000000),
      recommended: KellyTier.half,
      baseAmount: 1000000,
    );
    expect((await repo.recent()).first.note, isNull);

    await repo.updateNote(id, '加仓提醒');
    expect((await repo.recent()).first.note, '加仓提醒');

    await repo.updateNote(id, null);
    expect((await repo.recent()).first.note, isNull);
  });

  test('clearAll 清空全部，delete 删除单条', () async {
    final a = await repo.insert(
      p: 0.55,
      b: 2.0,
      result: computeKelly(p: 0.55, b: 2.0, investableFen: 1000000),
      recommended: KellyTier.half,
      baseAmount: 1000000,
    );
    await repo.insert(
      p: 0.7,
      b: 3.0,
      result: computeKelly(p: 0.7, b: 3.0, investableFen: 1000000),
      recommended: KellyTier.half,
      baseAmount: 1000000,
    );
    expect((await repo.recent()).length, 2);

    await repo.delete(a);
    expect((await repo.recent()).length, 1);

    await repo.clearAll();
    expect(await repo.recent(), isEmpty);
    expect(await repo.all(), isEmpty);
  });

  test('recent 按 happened_at 倒序且受 limit 限制', () async {
    // model 直接构造以控制时间；先清表再逐条 insert 无法控制 happened_at，
    // 故用两条 insert（时间递增）验证倒序：后插入的应排前。
    await repo.insert(
      p: 0.4,
      b: 1.5,
      result: computeKelly(p: 0.4, b: 1.5, investableFen: 1000000),
      recommended: KellyTier.half,
      baseAmount: 1000000,
    );
    await repo.insert(
      p: 0.8,
      b: 4.0,
      result: computeKelly(p: 0.8, b: 4.0, investableFen: 1000000),
      recommended: KellyTier.half,
      baseAmount: 1000000,
    );
    final list = await repo.recent(limit: 1);
    expect(list.length, 1);
    expect(list.first.p, 0.8); // 后插入（时间更晚）排前
  });
}
