/// 储蓄法则：把账户总额按常见理财比例拆成几份用途（333 / 532 / 631 / 6211 / 4321）。
library;

import '../models/asset_class.dart';

class SavingRulePart {
  final String label; // 用途
  final double ratio; // 0–1
  final String note; // 说明
  final AssetClass assetClass; // 一键生成储蓄方式时的资产类别
  final bool investable; // 一键生成时是否计入可投资资金
  const SavingRulePart(
    this.label,
    this.ratio,
    this.note, {
    this.assetClass = AssetClass.cash,
    this.investable = true,
  });
}

/// 一键生成储蓄方式用的模板（名称 / 资产类别 / 是否计入可投资）
class VehicleTemplate {
  final String name;
  final AssetClass assetClass;
  final bool investable;
  const VehicleTemplate(this.name, this.assetClass, this.investable);
}

class SavingRule {
  final String code;
  final String name;
  final String subtitle;
  final List<SavingRulePart> parts;
  const SavingRule(this.code, this.name, this.subtitle, this.parts);

  double get ratioSum => parts.fold(0.0, (s, p) => s + p.ratio);
}

class SavingRules {
  static const r333 = SavingRule('r333', '333 存钱法', '三等分：生活 · 储蓄 · 投资', [
    SavingRulePart('生活必需', 1 / 3, '房租、餐饮、交通等刚性开销'),
    SavingRulePart('强制储蓄', 1 / 3, '活期/定存/货币基金等低风险储蓄',
        investable: false),
    SavingRulePart('投资增值', 1 / 3, '指数基金、股票等长期投资',
        assetClass: AssetClass.equity),
  ]);

  static const r532 = SavingRule('r532', '532 存钱法', '50% 生活 · 30% 储蓄 · 20% 投资', [
    SavingRulePart('必要开销', 0.5, '生活必需与固定支出'),
    SavingRulePart('储蓄打底', 0.3, '定期、大额存单、货币基金',
        investable: false),
    SavingRulePart('投资增值', 0.2, '权益类与长期投资',
        assetClass: AssetClass.equity),
  ]);

  static const r631 = SavingRule('r631', '631 存钱法', '60% 生活 · 30% 储蓄 · 10% 保障', [
    SavingRulePart('生活开支', 0.6, '日常消费与固定支出'),
    SavingRulePart('强制储蓄', 0.3, '存款、货基等低风险储蓄',
        investable: false),
    SavingRulePart('保障配置', 0.1, '保险与应急金', investable: false),
  ]);

  static const r6211 = SavingRule(
      'r6211', '6211 存钱法', '60% 生活 · 20% 储蓄 · 10% 投资 · 10% 保障', [
    SavingRulePart('生活开支', 0.6, '日常消费与固定支出'),
    SavingRulePart('强制储蓄', 0.2, '存款、货基等低风险储蓄',
        investable: false),
    SavingRulePart('投资增值', 0.1, '权益类与长期投资',
        assetClass: AssetClass.equity),
    SavingRulePart('保障配置', 0.1, '保险与应急金', investable: false),
  ]);

  static const r4321 = SavingRule(
      'r4321', '4321 理财法则', '40% 投资 · 30% 生活 · 20% 储蓄 · 10% 保障', [
    SavingRulePart('投资增值', 0.4, '权益类、长期投资或房贷之外的投资',
        assetClass: AssetClass.equity),
    SavingRulePart('生活开销', 0.3, '日常消费与固定支出'),
    SavingRulePart('强制储蓄', 0.2, '存款、货基等低风险储蓄',
        investable: false),
    SavingRulePart('保障配置', 0.1, '保险与应急金', investable: false),
  ]);

  static const List<SavingRule> all = [r333, r532, r631, r6211, r4321];

  static SavingRule byCode(String code) =>
      all.firstWhere((r) => r.code == code, orElse: () => r333);

  /// 按法则生成对应储蓄方式的模板（一键落库用，名称与法则各部分一一对应）。
  static List<VehicleTemplate> templates(SavingRule rule) => rule.parts
      .map((p) => VehicleTemplate(p.label, p.assetClass, p.investable))
      .toList();

  /// 按总额（分）切分到各部分，最大余数法保证合计恒等于 totalFen、无尾差。
  static List<int> allocate(SavingRule rule, int totalFen) {
    final n = rule.parts.length;
    if (totalFen <= 0 || n == 0) return List<int>.filled(n, 0);
    final raw = rule.parts.map((p) => totalFen * p.ratio).toList();
    final base = raw.map((v) => v.floor()).toList();
    var rest = totalFen - base.fold<int>(0, (s, v) => s + v);
    final order = List<int>.generate(n, (i) => i)
      ..sort((a, b) => (raw[b] - base[b]).compareTo(raw[a] - base[a]));
    var i = 0;
    while (rest > 0) {
      base[order[i % n]] += 1;
      rest--;
      i++;
    }
    return base;
  }

  /// 导出为可复制文本（用于粘贴到备忘录/分享）。
  static String toText(SavingRule rule, int totalFen, String totalLabel) {
    final amounts = allocate(rule, totalFen);
    final buf = StringBuffer()
      ..writeln('${rule.name} · $totalLabel')
      ..writeln(rule.subtitle)
      ..writeln('');
    for (var i = 0; i < rule.parts.length; i++) {
      final p = rule.parts[i];
      final yuan = (amounts[i] / 100).toStringAsFixed(2);
      buf.writeln('${p.label} ${(p.ratio * 100).toStringAsFixed(1)}%：¥$yuan');
      buf.writeln('  ${p.note}');
    }
    return buf.toString().trimRight();
  }
}
