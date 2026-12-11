import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/models/kelly_record.dart';
import 'package:yongli_accounting/utils/kelly_calc.dart';
import 'package:yongli_accounting/utils/kelly_record_ext.dart';

KellyRecord _rec({
  required String id,
  required double p,
  required double b,
  String? note,
  int? base,
  int? suggested,
  DateTime? at,
}) {
  return KellyRecord(
    id: id,
    p: p,
    b: b,
    fFull: p - (1 - p) / b,
    fHalf: (p - (1 - p) / b) / 2,
    fThird: (p - (1 - p) / b) / 3,
    recommended: KellyTier.half,
    baseAmount: base,
    suggestedAmount: suggested,
    note: note,
    happenedAt: at ?? DateTime(2026, 1, 1, 10, 0),
  );
}

void main() {
  final list = [
    _rec(id: 'a', p: 0.55, b: 2.0, note: '某只股票建仓参考'),
    _rec(id: 'b', p: 0.70, b: 3.0, note: '定投加仓', base: 100000, suggested: 20000),
    _rec(id: 'c', p: 0.40, b: 1.5),
  ];

  group('filterKellyRecords', () {
    test('空筛选返回原列表（同一实例）', () {
      final out = filterKellyRecords(list, const KellyFilter());
      expect(out, same(list));
    });

    test('关键词匹配备注', () {
      final out = filterKellyRecords(list, const KellyFilter(keyword: '股票'));
      expect(out.map((e) => e.id).toList(), ['a']);
    });

    test('关键词匹配参数字符串（p=40）', () {
      final out = filterKellyRecords(list, const KellyFilter(keyword: '40'));
      expect(out.map((e) => e.id).toList(), ['c']);
    });

    test('关键词不区分大小写', () {
      final out =
          filterKellyRecords(list, const KellyFilter(keyword: '定投'));
      expect(out.map((e) => e.id).toList(), ['b']);
    });

    test('胜率下限 pMin', () {
      final out = filterKellyRecords(list, const KellyFilter(pMin: 0.55));
      expect(out.map((e) => e.id).toList()..sort(), ['a', 'b']);
    });

    test('胜率上限 pMax', () {
      final out = filterKellyRecords(list, const KellyFilter(pMax: 0.5));
      expect(out.map((e) => e.id).toList(), ['c']);
    });

    test('盈亏比范围 bMin/bMax', () {
      final out =
          filterKellyRecords(list, const KellyFilter(bMin: 1.5, bMax: 2.5));
      expect(out.map((e) => e.id).toList(), ['a', 'c']);
    });

    test('多条件组合（关键词 + p范围 + b范围）', () {
      final out = filterKellyRecords(
        list,
        const KellyFilter(keyword: '加', pMin: 0.6, bMin: 2.5),
      );
      expect(out.map((e) => e.id).toList(), ['b']);
    });

    test('无匹配返回空列表', () {
      final out =
          filterKellyRecords(list, const KellyFilter(keyword: '不存在'));
      expect(out, isEmpty);
    });

    test('KellyFilter.isEmpty 判断', () {
      expect(const KellyFilter().isEmpty, isTrue);
      expect(const KellyFilter(keyword: '').isEmpty, isTrue);
      expect(const KellyFilter(pMin: 0.1).isEmpty, isFalse);
      expect(const KellyFilter(keyword: 'x').isEmpty, isFalse);
    });
  });

  group('exportKellyCsv', () {
    test('空列表只输出表头一行', () {
      final csv = exportKellyCsv([]);
      final lines = csv.split('\n');
      expect(lines.length, 1);
      expect(lines.first, contains('时间'));
      expect(lines.first, contains('备注'));
    });

    test('含逗号的备注被双引号包裹并转义', () {
      final csv = exportKellyCsv([
        _rec(id: 'x', p: 0.5, b: 2.0, note: 'a,b"c'),
      ]);
      expect(csv, contains('"a,b""c"'));
    });

    test('金额单位为元（分转元保留两位）', () {
      final csv = exportKellyCsv([
        _rec(id: 'x', p: 0.5, b: 2.0, base: 1050000, suggested: 170625),
      ]);
      expect(csv, contains('10500.00'));
      expect(csv, contains('1706.25'));
    });

    test('胜率/盈亏比保留两位小数', () {
      final csv = exportKellyCsv([_rec(id: 'x', p: 0.55, b: 2.0)]);
      expect(csv, contains('55.00'));
      expect(csv, contains('2.00'));
    });
  });

  group('exportKellyText', () {
    test('空列表提示文案', () {
      expect(exportKellyText([]), contains('暂无'));
    });

    test('多条记录含条数与关键信息', () {
      final text = exportKellyText(list);
      expect(text, contains('共 3 条'));
      expect(text, contains('p=55.0%'));
      expect(text, contains('p=70.0%'));
      expect(text, contains('备注：某只股票建仓参考'));
      expect(text, contains('¥1000.00')); // base 100000 分 = 1000.00 元
    });
  });
}
