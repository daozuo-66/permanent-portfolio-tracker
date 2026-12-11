import 'package:flutter_test/flutter_test.dart';

import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/utils/rebalance_calc.dart';

/// 构造当前四类金额（分）
Map<String, int> cur({int e = 0, int b = 0, int c = 0, int g = 0}) =>
    {'equity': e, 'bond': b, 'cash': c, 'gold': g};

/// 构造目标占比（百分比，和应为 100）
Map<String, double> tgt(
        {double e = 25, double b = 25, double c = 25, double g = 25}) =>
    {'equity': e, 'bond': b, 'cash': c, 'gold': g};

void main() {
  group('computeRebalance - 偏离判定', () {
    test('现金 100% 其余 0%：全部偏离，现金 +75% 其余 -25%', () {
      final r = computeRebalance(cur(c: 1000000), tgt(), 5);
      expect(r.total, 1000000);
      expect(r.anyDeviated, isTrue);

      final cash = r.rowOf('cash');
      expect(cash.currentRatio, closeTo(1.0, 1e-9));
      expect(cash.targetRatio, closeTo(0.25, 1e-9));
      expect(cash.deviationPct, closeTo(75.0, 1e-9));
      expect(cash.isDeviated, isTrue);

      for (final code in ['equity', 'bond', 'gold']) {
        final row = r.rowOf(code);
        expect(row.deviationPct, closeTo(-25.0, 1e-9));
        expect(row.isDeviated, isTrue);
      }
    });

    test('四类各 25%：无偏离，无调仓', () {
      final r = computeRebalance(cur(e: 25, b: 25, c: 25, g: 25), tgt(), 5);
      expect(r.anyDeviated, isFalse);
      expect(r.totalInFen, 0);
      expect(r.totalOutFen, 0);
      expect(r.movements, isEmpty);
      for (final row in r.rows) {
        expect(row.isDeviated, isFalse);
        expect(row.rebalanceFen, 0);
      }
    });

    test('偏离恰好等于阈值不算偏离（严格 > ）', () {
      // equity 31% -> 偏差 +6%；阈值 6 时不偏离，阈值 5 时偏离
      final r6 = computeRebalance(
          cur(e: 3100, b: 2300, c: 2300, g: 2300), tgt(), 6);
      expect(r6.rowOf('equity').isDeviated, isFalse);
      expect(r6.anyDeviated, isFalse);

      final r5 = computeRebalance(
          cur(e: 3100, b: 2300, c: 2300, g: 2300), tgt(), 5);
      expect(r5.rowOf('equity').isDeviated, isTrue);
    });

    test('阈值 0：完全相等不偏离，微小偏差即偏离', () {
      final exact = computeRebalance(
          cur(e: 2500, b: 2500, c: 2500, g: 2500), tgt(), 0);
      expect(exact.anyDeviated, isFalse);

      final off = computeRebalance(
          cur(e: 2501, b: 2500, c: 2500, g: 2499), tgt(), 0);
      expect(off.rowOf('equity').isDeviated, isTrue);
      expect(off.rowOf('gold').isDeviated, isTrue);
    });

    test('未超阈值的偏差标记为正常', () {
      // equity 28% 偏差 +3% < 5 -> 正常
      final r = computeRebalance(
          cur(e: 2800, b: 2400, c: 2400, g: 2400), tgt(), 5);
      expect(r.anyDeviated, isFalse);
      expect(r.rowOf('equity').isDeviated, isFalse);
    });
  });

  group('computeRebalance - 调仓金额', () {
    test('单类超配：调出金额 = 当前 − 目标', () {
      // 现金 ¥10000 (1000000 分)，目标 25% -> 应保留 250000，调出 750000
      final r = computeRebalance(cur(c: 1000000), tgt(), 5);
      expect(r.rowOf('cash').rebalanceFen, -750000); // 调出 750000
      expect(r.rowOf('equity').rebalanceFen, 250000); // 调入 250000
      expect(r.rowOf('bond').rebalanceFen, 250000);
      expect(r.rowOf('gold').rebalanceFen, 250000);
    });

    test('调入合计恒等于调出合计（平衡）', () {
      final r = computeRebalance(cur(c: 1000000), tgt(), 5);
      expect(r.totalInFen, 750000);
      expect(r.totalOutFen, 750000);
      expect(r.isBalanced, isTrue);
    });

    test('最大余数法：目标金额之和恰等于总额（无分摊尾差）', () {
      // 总额 101 分，目标均分 25% -> 每类 25.25，floor 后余 1 分给 equity
      final r = computeRebalance(cur(e: 101), tgt(), 5);
      expect(r.total, 101);
      final sumTarget = r.rows.fold<int>(0, (s, row) => s + row.targetAmount);
      expect(sumTarget, r.total); // Σ targetAmount == total
      // 余数给了 equity（fractions 相等，顺序优先）
      expect(r.rowOf('equity').targetAmount, 26);
      expect(r.rowOf('bond').targetAmount, 25);
      expect(r.rowOf('cash').targetAmount, 25);
      expect(r.rowOf('gold').targetAmount, 25);
      // 平衡依然成立
      expect(r.isBalanced, isTrue);
    });

    test('总额除不尽时各类目标金额求和仍等于总额', () {
      final r = computeRebalance(cur(e: 1234567), tgt(e: 30, b: 20, c: 30, g: 20), 5);
      final sumTarget = r.rows.fold<int>(0, (s, row) => s + row.targetAmount);
      expect(sumTarget, r.total);
      expect(r.isBalanced, isTrue);
    });

    test('调仓后占比等于目标占比（归一化后）', () {
      final r = computeRebalance(cur(c: 1000000), tgt(), 5);
      for (final row in r.rows) {
        expect(
          r.postRebalanceRatios[row.code],
          closeTo(row.targetRatio, 1e-9),
        );
      }
      expect(r.postRebalanceRatios['equity'], closeTo(0.25, 1e-9));
    });
  });

  group('computeRebalance - movements 配对', () {
    test('单源多目标：现金分别调入股/债/金', () {
      final r = computeRebalance(cur(c: 1000000), tgt(), 5);
      expect(r.movements.length, 3);
      // 现金 -> 股票 250000
      final m1 = r.movements[0];
      expect(m1.fromClass, 'cash');
      expect(m1.toClass, 'equity');
      expect(m1.amountFen, 250000);
      // 现金 -> 债券 250000
      expect(r.movements[1].fromClass, 'cash');
      expect(r.movements[1].toClass, 'bond');
      expect(r.movements[1].amountFen, 250000);
      // 现金 -> 黄金 250000
      expect(r.movements[2].fromClass, 'cash');
      expect(r.movements[2].toClass, 'gold');
      expect(r.movements[2].amountFen, 250000);
    });

    test('movements 金额守恒：每类净调入 = rebalanceFen', () {
      // 股票多、现金少、黄金多、债券少 -> 两个源两个目标
      final r = computeRebalance(
          cur(e: 4000, g: 4000, c: 1000, b: 1000), tgt(), 5);
      // 汇总每类净流入
      final net = <String, int>{};
      for (final m in r.movements) {
        net[m.fromClass] = (net[m.fromClass] ?? 0) - m.amountFen;
        net[m.toClass] = (net[m.toClass] ?? 0) + m.amountFen;
      }
      for (final row in r.rows) {
        expect(net[row.code] ?? 0, row.rebalanceFen,
            reason: '${row.code} 净流动应等于 rebalanceFen');
      }
    });

    test('无偏离时无 movements', () {
      final r = computeRebalance(cur(e: 25, b: 25, c: 25, g: 25), tgt(), 5);
      expect(r.movements, isEmpty);
    });

    test('movements 金额总和 = 调入合计 = 调出合计', () {
      final r = computeRebalance(
          cur(e: 6000, b: 1000, c: 2000, g: 1000), tgt(), 5);
      final moved = r.movements.fold<int>(0, (s, m) => s + m.amountFen);
      expect(moved, r.totalInFen);
      expect(moved, r.totalOutFen);
    });
  });

  group('computeRebalance - 空态与容错', () {
    test('总额为 0：不判定偏离，无调仓，占比全 0', () {
      final r = computeRebalance(cur(), tgt(), 5);
      expect(r.total, 0);
      expect(r.anyDeviated, isFalse);
      expect(r.movements, isEmpty);
      expect(r.isBalanced, isTrue);
      for (final row in r.rows) {
        expect(row.currentRatio, 0.0);
        expect(row.targetRatio, 0.0);
        expect(row.rebalanceFen, 0);
      }
    });

    test('缺省类别按 0 处理', () {
      final r = computeRebalance({'cash': 100}, tgt(), 5);
      expect(r.rowOf('equity').amount, 0);
      expect(r.total, 100);
    });

    test('目标占比和不为 100 时按比例归一化', () {
      // 10/10/10/10 和为 40 -> 归一化后每类 25%
      final r = computeRebalance(cur(c: 1000000), tgt(e: 10, b: 10, c: 10, g: 10), 5);
      expect(r.postRebalanceRatios['equity'], closeTo(0.25, 1e-9));
      expect(r.postRebalanceRatios['cash'], closeTo(0.25, 1e-9));
      // 30/10/30/30 和为 100 -> 不需缩放，equity 目标 30%
      final r2 = computeRebalance(
          cur(c: 1000000), tgt(e: 30, b: 10, c: 30, g: 30), 5);
      expect(r2.postRebalanceRatios['equity'], closeTo(0.30, 1e-9));
      expect(r2.postRebalanceRatios['bond'], closeTo(0.10, 1e-9));
    });

    test('目标全 0 时回退为均分且不崩（norm 兜底 + 循环分摊）', () {
      final r = computeRebalance(cur(c: 100), tgt(e: 0, b: 0, c: 0, g: 0), 5);
      expect(r.total, 100);
      // 全 0 目标归一化兜底为 100：每类 exact=0，余数 100 循环均分到四类
      final sumTarget = r.rows.fold<int>(0, (s, row) => s + row.targetAmount);
      expect(sumTarget, r.total); // Σ targetAmount == total 不变式仍成立
      expect(r.isBalanced, isTrue);
      for (final row in r.rows) {
        expect(r.postRebalanceRatios[row.code], closeTo(0.25, 1e-9));
      }
    });
  });

  group('computeRebalance - 行顺序与结构', () {
    test('rows 顺序同 AssetClass.four', () {
      final r = computeRebalance(cur(), tgt(), 5);
      expect(r.rows.map((row) => row.code).toList(),
          AssetClass.four.map((c) => c.code).toList());
    });

    test('rowOf 取指定类别', () {
      final r = computeRebalance(cur(e: 123), tgt(), 5);
      expect(r.rowOf('equity').amount, 123);
      expect(r.rowOf('nonexistent').code, r.rows.first.code); // orElse 兜底
    });
  });
}
