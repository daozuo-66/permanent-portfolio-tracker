import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/kelly_record.dart';
import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/kelly_calc.dart';
import '../../utils/kelly_record_ext.dart';
import '../../utils/money_utils.dart';

/// 凯利计算页：输入胜率/盈亏比 → 输出全/半/1/3 凯利三档仓位 + 金额换算。
class KellyPage extends ConsumerStatefulWidget {
  const KellyPage({super.key});

  @override
  ConsumerState<KellyPage> createState() => _KellyPageState();
}

class _KellyPageState extends ConsumerState<KellyPage> {
  late final TextEditingController _pCtrl;
  late final TextEditingController _bCtrl;
  bool _showFormula = false;
  bool _showFilterBar = false;

  // 筛选栏控制器：关键词 + 胜率范围（%）+ 盈亏比范围
  late final TextEditingController _kwCtrl;
  late final TextEditingController _pMinCtrl;
  late final TextEditingController _pMaxCtrl;
  late final TextEditingController _bMinCtrl;
  late final TextEditingController _bMaxCtrl;

  @override
  void initState() {
    super.initState();
    // 默认填入 PRD 示例 A 参数，首屏即有可解读的结果
    _pCtrl = TextEditingController(text: '55');
    _bCtrl = TextEditingController(text: '2.0');
    _pCtrl.addListener(_onChanged);
    _bCtrl.addListener(_onChanged);

    _kwCtrl = TextEditingController();
    _pMinCtrl = TextEditingController();
    _pMaxCtrl = TextEditingController();
    _bMinCtrl = TextEditingController();
    _bMaxCtrl = TextEditingController();
    for (final c in [_kwCtrl, _pMinCtrl, _pMaxCtrl, _bMinCtrl, _bMaxCtrl]) {
      c.addListener(_applyFilter);
    }
  }

  @override
  void dispose() {
    _pCtrl.removeListener(_onChanged);
    _bCtrl.removeListener(_onChanged);
    _pCtrl.dispose();
    _bCtrl.dispose();
    for (final c in [_kwCtrl, _pMinCtrl, _pMaxCtrl, _bMinCtrl, _bMaxCtrl]) {
      c.removeListener(_applyFilter);
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() => setState(() {});

  /// 输入的胜率（0–1）或 null
  double? get _p {
    final v = double.tryParse(_pCtrl.text.trim());
    return v == null ? null : v / 100;
  }

  /// 输入的盈亏比或 null
  double? get _b => double.tryParse(_bCtrl.text.trim());

  @override
  Widget build(BuildContext context) {
    final investableAsync = ref.watch(investableTotalProvider);
    final netAssetAsync = ref.watch(netAssetProvider);
    final defaultTier = ref.watch(kellyDefaultTierProvider);

    final investable = investableAsync.value ?? 0;
    final netAsset = netAssetAsync.value ?? 0;
    final amountDisabled = netAsset <= 0;

    final error = kellyInputError(_p, _b);
    KellyResult? result;
    if (error == null && _p != null && _b != null) {
      result = computeKelly(p: _p!, b: _b!, investableFen: investable);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('凯利计算')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          if (amountDisabled) _netAssetWarning(),
          _inputCard(error),
          if (result != null) _resultCard(result, defaultTier, amountDisabled),
          const SizedBox(height: 12),
          _historySection(),
          const SizedBox(height: 12),
          _whyHalfKelly(),
          const SizedBox(height: 12),
          _formulaSection(),
          const SizedBox(height: 12),
          _riskDisclaimer(),
        ],
      ),
    );
  }

  Widget _netAssetWarning() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.accent.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.accent, size: 20),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              '净资产为负/零，仓位金额换算已禁用（仅显示百分比）。建议优先清偿负债，或切换为「仅可投资金融资产」统计。',
              style: TextStyle(fontSize: 12, color: AppColors.ink, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputCard(String? error) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('参数输入',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _pCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: '预期胜率 p',
                    suffixText: '%',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _bCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: '预期盈亏比 b',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(error,
                style: const TextStyle(fontSize: 12, color: AppColors.accent)),
          ],
          const SizedBox(height: 8),
          const Text(
            '胜率 0%–100%；盈亏比 = 预期盈利 / 预期亏损，须 > 0。',
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _resultCard(KellyResult r, KellyTier defaultTier, bool amountDisabled) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('计算结果',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink)),
                    const SizedBox(height: 2),
                    Text(
                      amountDisabled
                          ? '金额换算已禁用'
                          : '基数：可投资金额 ${MoneyUtil.format(r.investableFen)}',
                      style: const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 30,
                child: OutlinedButton.icon(
                  onPressed: () => _saveToHistory(r, defaultTier),
                  icon: const Icon(Icons.bookmark_border, size: 15),
                  label: const Text('保存',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    side: const BorderSide(color: AppColors.accent),
                    foregroundColor: AppColors.accent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6)),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'f* = ${(r.fStar * 100).toStringAsFixed(2)}%'
            '${r.negativeExpectation ? '（≤ 0，负期望）' : ''}',
            style: TextStyle(
                fontSize: 12,
                color: r.negativeExpectation ? AppColors.accent : AppColors.muted),
          ),
          if (r.warning != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.accent.withOpacity(0.06),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.accent),
              ),
              child: Text(r.warning!,
                  style:
                      const TextStyle(fontSize: 12, color: AppColors.accent)),
            ),
          ],
          if (r.negativeExpectation) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accent.withOpacity(0.06),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.accent),
              ),
              child: const Text(
                '不建议建仓',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent),
              ),
            ),
          ],
          const SizedBox(height: 12),
          ...r.tiers.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _tierRow(t, t.tier == defaultTier, amountDisabled),
              )),
        ],
      ),
    );
  }

  Widget _tierRow(KellyTierResult t, bool isDefault, bool amountDisabled) {
    final highlight = isDefault;
    final danger = t.leverageNeeded;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.accent.withOpacity(0.06)
            : AppColors.bg2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? AppColors.accent : AppColors.rule,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      t.tier.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: highlight ? AppColors.accent : AppColors.ink,
                      ),
                    ),
                    if (highlight) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('默认推荐',
                            style: TextStyle(
                                fontSize: 10,
                                color: AppColors.surface,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                    if (danger) ...[
                      const SizedBox(width: 6),
                      const Text('需杠杆 · 高风险',
                          style: TextStyle(
                              fontSize: 10,
                              color: AppColors.accent,
                              fontWeight: FontWeight.w600)),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(t.note,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.muted)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                ratioToPercent(t.ratio),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: highlight ? AppColors.accent : AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              if (!amountDisabled)
                Text(MoneyUtil.format(t.amountFen),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.muted))
              else
                const Text('金额已禁用',
                    style:
                        TextStyle(fontSize: 11, color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _saveToHistory(KellyResult r, KellyTier defaultTier) async {
    // 保存前可选填写备注（取消则不保存）
    final note = await _showNoteDialog(title: '保存到历史');
    if (!mounted || note == null) return;
    try {
      await ref.read(kellyRecordRepoProvider).insert(
            p: r.p,
            b: r.b,
            result: r,
            recommended: defaultTier,
            baseAmount: r.investableFen,
            note: note.trim().isEmpty ? null : note.trim(),
          );
      ref.invalidate(kellyRecordsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('已保存到历史'), duration: Duration(seconds: 1)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('保存失败'), duration: Duration(seconds: 1)));
    }
  }

  /// 弹出备注输入框。返回 null 表示取消，返回字符串（可空串）表示确认。
  ///
  /// controller 由 [_NoteDialog] 自身 State 持有并在对话框退出动画结束后
  /// dispose，避免 showDialog 返回后立即 dispose 导致退出动画期间
  /// “TextEditingController used after being disposed”。
  Future<String?> _showNoteDialog({String? initial, required String title}) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => _NoteDialog(title: title, initial: initial),
    );
  }

  Future<void> _editNote(KellyRecord rec) async {
    final note = await _showNoteDialog(initial: rec.note, title: '编辑备注');
    if (!mounted || note == null) return;
    await ref
        .read(kellyRecordRepoProvider)
        .updateNote(rec.id, note.trim().isEmpty ? null : note.trim());
    ref.invalidate(kellyRecordsProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('备注已更新'), duration: Duration(seconds: 1)));
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空全部历史？'),
        content: const Text('将删除所有凯利计算历史记录，此操作不可撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('清空',
                  style: TextStyle(color: AppColors.accent))),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(kellyRecordRepoProvider).clearAll();
    ref.invalidate(kellyRecordsProvider);
    _resetFilter();
    setState(() => _showFilterBar = false);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已清空全部历史')));
  }

  Future<void> _export() async {
    final all = await ref.read(filteredKellyRecordsProvider.future);
    if (!mounted) return;
    if (all.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('没有可导出的记录')));
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.notes_outlined),
            title: const Text('复制为可读文本'),
            onTap: () => Navigator.pop(ctx, 'text'),
          ),
          ListTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: const Text('复制为 CSV 表格'),
            onTap: () => Navigator.pop(ctx, 'csv'),
          ),
        ]),
      ),
    );
    if (choice == null) return;
    final text =
        choice == 'csv' ? exportKellyCsv(all) : exportKellyText(all);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(choice == 'csv'
          ? 'CSV 已复制到剪贴板，可粘贴到表格/笔记分享'
          : '内容已复制到剪贴板，可粘贴分享'),
      duration: const Duration(seconds: 2),
    ));
  }

  /* ---------- 筛选 ---------- */

  void _toggleFilter() => setState(() => _showFilterBar = !_showFilterBar);

  void _applyFilter() {
    double? parse(String s) => double.tryParse(s.trim());
    final pMin = parse(_pMinCtrl.text);
    final pMax = parse(_pMaxCtrl.text);
    ref.read(kellyFilterProvider.notifier).set(KellyFilter(
          keyword:
              _kwCtrl.text.trim().isEmpty ? null : _kwCtrl.text.trim(),
          pMin: pMin == null ? null : pMin / 100,
          pMax: pMax == null ? null : pMax / 100,
          bMin: parse(_bMinCtrl.text),
          bMax: parse(_bMaxCtrl.text),
        ));
  }

  void _resetFilter() {
    _kwCtrl.clear();
    _pMinCtrl.clear();
    _pMaxCtrl.clear();
    _bMinCtrl.clear();
    _bMaxCtrl.clear();
    ref.read(kellyFilterProvider.notifier).reset();
  }

  Future<void> _deleteRecord(String id) async {
    await ref.read(kellyRecordRepoProvider).delete(id);
    ref.invalidate(kellyRecordsProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('已删除'), duration: Duration(seconds: 1)));
  }

  /// 复用一条历史记录的 p / b 参数，触发重算。
  void _reuse(KellyRecord rec) {
    _pCtrl.text = (rec.p * 100).toStringAsFixed(2);
    _bCtrl.text = rec.b.toStringAsFixed(2);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('已复用参数'), duration: Duration(seconds: 1)));
  }

  String _fmtTime(DateTime t) {
    final l = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.month)}/${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  Widget _historySection() {
    final async = ref.watch(filteredKellyRecordsProvider);
    final filter = ref.watch(kellyFilterProvider);
    final filterActive = !filter.isEmpty;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.rule),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history, size: 18, color: AppColors.accent2),
              const SizedBox(width: 6),
              const Text('历史计算',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink)),
              if (filterActive) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text('筛选中',
                      style: TextStyle(
                          fontSize: 10,
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600)),
                ),
              ],
              const Spacer(),
              if (async.value != null)
                Text('${async.value!.length} 条',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.muted)),
              _iconBtn(Icons.filter_list, _toggleFilter,
                  tooltip: '筛选', active: _showFilterBar || filterActive),
              _iconBtn(Icons.ios_share, _export, tooltip: '导出分享'),
              _iconBtn(Icons.delete_sweep_outlined, _clearAll,
                  tooltip: '清空全部'),
            ],
          ),
          if (_showFilterBar) _filterBar(),
          const SizedBox(height: 10),
          async.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (e, _) => const Text('加载失败',
                style: TextStyle(fontSize: 12, color: AppColors.accent)),
            data: (list) {
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                      filterActive
                          ? '没有符合筛选条件的记录，试试调整或重置筛选。'
                          : '暂无历史记录。在结果卡右上角点击「保存」，可随时复用该组参数。',
                      style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                          height: 1.5)),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < list.length; i++) ...[
                    _historyItem(list[i]),
                    if (i != list.length - 1) const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _iconBtn(IconData icon, VoidCallback onTap,
      {required String tooltip, bool active = false}) {
    return IconButton(
      icon: Icon(icon,
          size: 18, color: active ? AppColors.accent : AppColors.muted),
      onPressed: onTap,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      splashRadius: 18,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
    );
  }

  Widget _filterBar() {
    const base = InputDecoration(
      isDense: true,
      border: OutlineInputBorder(),
      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    );
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bg2,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _kwCtrl,
            decoration: base.copyWith(
              hintText: '搜索备注 / 参数 / 时间',
              prefixIcon: const Icon(Icons.search, size: 16),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                  child: TextField(
                      controller: _pMinCtrl,
                      keyboardType: TextInputType.number,
                      decoration: base.copyWith(labelText: '胜率≥%'))),
              const SizedBox(width: 6),
              Expanded(
                  child: TextField(
                      controller: _pMaxCtrl,
                      keyboardType: TextInputType.number,
                      decoration: base.copyWith(labelText: '胜率≤%'))),
              const SizedBox(width: 6),
              Expanded(
                  child: TextField(
                      controller: _bMinCtrl,
                      keyboardType: TextInputType.number,
                      decoration: base.copyWith(labelText: '盈亏比≥'))),
              const SizedBox(width: 6),
              Expanded(
                  child: TextField(
                      controller: _bMaxCtrl,
                      keyboardType: TextInputType.number,
                      decoration: base.copyWith(labelText: '盈亏比≤'))),
            ],
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
                onPressed: _resetFilter,
                child: const Text('重置筛选',
                    style: TextStyle(fontSize: 12))),
          ),
        ],
      ),
    );
  }

  Widget _historyItem(KellyRecord rec) {
    final hasNote = rec.note != null && rec.note!.trim().isNotEmpty;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _reuse(rec),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.bg2,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.rule),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(_fmtTime(rec.happenedAt),
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.muted)),
                      const SizedBox(width: 8),
                      Text(
                          'p=${(rec.p * 100).toStringAsFixed(1)}%  '
                          'b=${rec.b.toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '全 ${ratioToPercent(rec.fFull ?? 0)} · '
                    '半 ${ratioToPercent(rec.fHalf ?? 0)} · '
                    '1/3 ${ratioToPercent(rec.fThird ?? 0)}',
                    style:
                        const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                  if (rec.baseAmount != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '基数 ${MoneyUtil.format(rec.baseAmount!)} · '
                      '建议 ${rec.recommended.label} '
                      '${MoneyUtil.format(rec.suggestedAmount ?? 0)}',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.muted),
                    ),
                  ],
                  if (hasNote) ...[
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.sticky_note_2_outlined,
                            size: 12, color: AppColors.muted),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(rec.note!.trim(),
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.ink,
                                  height: 1.4)),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _iconBtn(Icons.edit_outlined, () => _editNote(rec),
                    tooltip: '编辑备注'),
                _iconBtn(Icons.close, () => _deleteRecord(rec.id),
                    tooltip: '删除'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _whyHalfKelly() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.rule),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tips_and_updates_outlined,
                  size: 18, color: AppColors.accent2),
              SizedBox(width: 6),
              Text('为何推荐半凯利',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink)),
            ],
          ),
          SizedBox(height: 6),
          Text(
            '全凯利是理论最优，但对 p、b 的估计误差极度敏感：参数小幅偏差就会让仓位大幅偏离最优。半凯利牺牲少量长期收益，显著降低估计误差与极端波动风险，实务中更稳健，故设为默认推荐。',
            style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _formulaSection() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.rule),
      ),
      child: ExpansionTile(
        shape: Border.all(color: Colors.transparent),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        title: const Text('公式说明',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.ink)),
        onExpansionChanged: (v) => setState(() => _showFormula = v),
        initiallyExpanded: _showFormula,
        children: const [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'f* = ( b · p − q ) / b     其中 q = 1 − p',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                  letterSpacing: 0.3),
            ),
          ),
          SizedBox(height: 8),
          Text(
            '• f*：建议仓位比例（0–1，即 0%–100%）\n'
            '• b：预期盈亏比（净赔率）= 预期盈利 / 预期亏损\n'
            '• p：预期胜率；q：预期败率 = 1 − p\n\n'
            '含义：使长期复合增长率最大化的单次下注比例。'
            '当 f* ≤ 0 时期望为负，不建仓；全凯利对参数误差敏感，'
            '故输出全 / 半 / 1/3 三档供选择。',
            style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _riskDisclaimer() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bg2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: AppColors.muted),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              '风险提示（常驻）：凯利公式输出高度依赖 p 与 b 的估计准确性，'
              '个人投资者通常难以精确估计，参数小幅偏差即可能导致仓位大幅偏离最优。'
              '本结果仅供参考，不构成任何投资建议；请结合自身风险承受能力决策，'
              '并警惕杠杆与集中持仓风险。',
              style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }
}

/// 备注输入对话框：自带 State 管理 TextEditingController 生命周期，
/// 确保 controller 在对话框退出动画结束后才被 dispose。
class _NoteDialog extends StatefulWidget {
  final String title;
  final String? initial;

  const _NoteDialog({required this.title, this.initial});

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initial ?? '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLines: 2,
        decoration: const InputDecoration(
          hintText: '可选：给这条记录加个备注（如“某只股票建仓参考”）',
          border: OutlineInputBorder(),
          isDense: true,
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('取消')),
        TextButton(
            onPressed: () => Navigator.pop(context, _ctrl.text),
            child: const Text('保存')),
      ],
    );
  }
}
