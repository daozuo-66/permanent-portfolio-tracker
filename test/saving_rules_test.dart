import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/utils/saving_rules.dart';

void main() {
  test('五种法则的比例之和均为 100%', () {
    expect(SavingRules.all.length, 5);
    for (final r in SavingRules.all) {
      expect((r.ratioSum - 1.0).abs() < 1e-9, isTrue,
          reason: '${r.name} 比例和应等于 1');
      expect(r.parts.every((p) => p.ratio > 0), isTrue);
    }
  });

  test('allocate 合计恒等于总额，且无负数', () {
    for (final r in SavingRules.all) {
      for (final total in [0, 1, 7, 100, 33333, 1000000, 123456789]) {
        final parts = SavingRules.allocate(r, total);
        expect(parts.length, r.parts.length);
        expect(parts.fold<int>(0, (s, v) => s + v), total,
            reason: '${r.name} $total');
        expect(parts.every((v) => v >= 0), isTrue);
      }
    }
  });

  test('333 法则：10000 元三等分，误差不超过 1 分', () {
    final parts =
        SavingRules.allocate(SavingRules.r333, 1000000); // ¥10000.00
    expect(parts.length, 3);
    for (final v in parts) {
      expect((v - 333333).abs() <= 1, isTrue);
    }
  });

  test('4321 法则：10000 元切成 4000/3000/2000/1000', () {
    final parts = SavingRules.allocate(SavingRules.r4321, 1000000);
    expect(parts, [400000, 300000, 200000, 100000]);
  });

  test('6211 法则：10000 元切成 6000/2000/1000/1000', () {
    final parts = SavingRules.allocate(SavingRules.r6211, 1000000);
    expect(parts, [600000, 200000, 100000, 100000]);
  });

  test('总额为 0 或负数时全部返回 0', () {
    for (final total in [0, -100]) {
      final parts = SavingRules.allocate(SavingRules.r532, total);
      expect(parts.every((v) => v == 0), isTrue);
    }
  });

  test('toText 输出包含法则名与各部分金额', () {
    final text =
        SavingRules.toText(SavingRules.r631, 1000000, '全部账户合计');
    expect(text, contains('631 存钱法'));
    expect(text, contains('全部账户合计'));
    expect(text, contains('生活开支 60.0%：¥6000.00'));
    expect(text, contains('强制储蓄 30.0%：¥3000.00'));
    expect(text, contains('保障配置 10.0%：¥1000.00'));
  });

  test('templates：与法则各部分一一对应，名称唯一、类别与可投资标记正确', () {
    final t333 = SavingRules.templates(SavingRules.r333);
    expect(t333.map((e) => e.name), ['生活必需', '强制储蓄', '投资增值']);
    expect(t333[0].assetClass, AssetClass.cash);
    expect(t333[0].investable, isTrue);
    expect(t333[1].investable, isFalse); // 强制储蓄不计入可投资
    expect(t333[2].assetClass, AssetClass.equity);

    for (final r in SavingRules.all) {
      final list = SavingRules.templates(r);
      expect(list.length, r.parts.length);
      expect(list.map((e) => e.name).toSet().length, list.length);
    }
  });
}
