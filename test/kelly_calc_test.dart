import 'package:flutter_test/flutter_test.dart';

import 'package:yongli_accounting/utils/kelly_calc.dart';

void main() {
  // ¥1,200,000 = 120,000,000 分（PRD 示例 A 的基数）
  const int baseA = 120000000;

  group('computeKelly - PRD 示例', () {
    test('示例 A：p=55% b=2.0 → 全 32.5% / 半 16.25% / 1/3 10.83%', () {
      final r = computeKelly(p: 0.55, b: 2.0, investableFen: baseA);
      expect(r.fStar, closeTo(0.325, 1e-9));
      expect(r.negativeExpectation, isFalse);
      expect(r.warning, isNull);

      expect(r.full.ratio, closeTo(0.325, 1e-9));
      expect(r.full.amountFen, 39000000); // ¥390,000
      expect(r.half.ratio, closeTo(0.1625, 1e-9));
      expect(r.half.amountFen, 19500000); // ¥195,000
      expect(r.third.ratio, closeTo(0.1083333, 1e-6));
      expect(r.third.amountFen, 13000000); // ¥130,000
    });

    test('示例 B：p=40% b=1.0 → f*=-20% 负期望，三档全 0', () {
      final r = computeKelly(p: 0.40, b: 1.0, investableFen: baseA);
      expect(r.fStar, closeTo(-0.20, 1e-9));
      expect(r.negativeExpectation, isTrue);
      for (final t in r.tiers) {
        expect(t.ratio, 0.0);
        expect(t.amountFen, 0);
      }
    });

    test('示例 C：p=70% b=3.0 → 全 60% / 半 30% / 1/3 20%', () {
      final r = computeKelly(p: 0.70, b: 3.0, investableFen: baseA);
      expect(r.fStar, closeTo(0.60, 1e-9));
      expect(r.full.ratio, closeTo(0.60, 1e-9));
      expect(r.half.ratio, closeTo(0.30, 1e-9));
      expect(r.third.ratio, closeTo(0.20, 1e-9));
    });
  });

  group('computeKelly - 边界：极端胜率', () {
    test('p=0 → f*=-1/b <0，负期望，附提示', () {
      final r = computeKelly(p: 0.0, b: 2.0, investableFen: baseA);
      expect(r.fStar, closeTo(-0.5, 1e-9));
      expect(r.negativeExpectation, isTrue);
      expect(r.warning, contains('胜率为 0'));
      for (final t in r.tiers) {
        expect(t.ratio, 0.0);
      }
    });

    test('p=1 → f*=100%，附极端值提示，非负期望', () {
      final r = computeKelly(p: 1.0, b: 2.0, investableFen: baseA);
      expect(r.fStar, closeTo(1.0, 1e-9));
      expect(r.negativeExpectation, isFalse);
      expect(r.warning, contains('p=1'));
      expect(r.full.ratio, closeTo(1.0, 1e-9));
      // f* = 1 不算 >1，无需杠杆
      expect(r.full.leverageNeeded, isFalse);
    });

    test('数学性质：p∈[0,1] 时 f* 恒 ≤ 1（不会触发杠杆）', () {
      // 用整数步长 i/20 精确取 [0,1]，避免浮点累加漂移越过 1
      for (var i = 0; i <= 20; i++) {
        final p = i / 20;
        for (final b in [0.5, 1.0, 2.0, 5.0, 10.0]) {
          final r = computeKelly(p: p, b: b, investableFen: 100000);
          expect(r.fStar, lessThanOrEqualTo(1.0 + 1e-9),
              reason: 'p=$p b=$b f*=${r.fStar}');
          for (final t in r.tiers) {
            expect(t.leverageNeeded, isFalse,
                reason: 'p=$p b=$b tier=${t.tier}');
          }
        }
      }
    });
  });

  group('kellyInputError - 输入校验', () {
    test('合法输入返回 null', () {
      expect(kellyInputError(0.5, 2.0), isNull);
      expect(kellyInputError(0.0, 1.0), isNull); // p=0 允许（计算时提示）
      expect(kellyInputError(1.0, 0.5), isNull); // p=1 允许
    });

    test('胜率越界拦截', () {
      expect(kellyInputError(-0.01, 2.0), contains('0%'));
      expect(kellyInputError(1.01, 2.0), contains('100%'));
    });

    test('胜率为空拦截', () {
      expect(kellyInputError(null, 2.0), isNotNull);
    });

    test('盈亏比 ≤ 0 拦截', () {
      expect(kellyInputError(0.5, 0), contains('大于 0'));
      expect(kellyInputError(0.5, -1), contains('大于 0'));
      expect(kellyInputError(0.5, null), isNotNull);
    });
  });

  group('computeKelly - 档位结构', () {
    test('tiers 顺序为 [全, 半, 1/3]', () {
      final r = computeKelly(p: 0.55, b: 2.0, investableFen: baseA);
      expect(r.tiers.map((t) => t.tier).toList(),
          [KellyTier.full, KellyTier.half, KellyTier.third]);
      expect(r.tiers.length, 3);
    });

    test('负期望时三档 note 均为「不建仓」', () {
      final r = computeKelly(p: 0.30, b: 1.0, investableFen: baseA);
      for (final t in r.tiers) {
        expect(t.note, '负期望，不建仓');
      }
    });

    test('正期望时半凯利 note 含「默认推荐」', () {
      final r = computeKelly(p: 0.55, b: 2.0, investableFen: baseA);
      expect(r.half.note, contains('默认推荐'));
    });

    test('investableFen 为 0 时金额全 0，比例不受影响', () {
      final r = computeKelly(p: 0.55, b: 2.0, investableFen: 0);
      expect(r.full.ratio, closeTo(0.325, 1e-9));
      expect(r.full.amountFen, 0);
    });
  });

  group('KellyTier 扩展与格式化', () {
    test('label 与 divisor', () {
      expect(KellyTier.full.label, '全凯利');
      expect(KellyTier.half.label, '半凯利');
      expect(KellyTier.third.label, '1/3 凯利');
      expect(KellyTier.full.divisor, 1);
      expect(KellyTier.half.divisor, 2);
      expect(KellyTier.third.divisor, 3);
    });

    test('ratioToPercent', () {
      expect(ratioToPercent(0.1625), '16.25%');
      expect(ratioToPercent(0.0), '0.00%');
      expect(ratioToPercent(1.0), '100.00%');
    });
  });
}
