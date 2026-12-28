import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../db/app_database.dart';
import '../../models/account.dart';
import '../../models/app_transaction.dart';
import '../../models/asset_class.dart';
import '../../models/category.dart';
import '../../models/saving_vehicle.dart';
import '../../providers/providers.dart';
import '../../repositories/clipboard_repository.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/money_utils.dart';
import '../../widgets/amount_keyboard.dart';

/// 记账录入页：四类交易 + 账户/储蓄方式两级选择 + 资产映射 + 金额键盘。
/// 传入 [editTx] 时为编辑模式（会先删除原记录再按新参数重写）。
/// 智能识别「改一下」流程复用 editTx 预填（未真实落库），通过 [pendingSource]
/// 标记来源，保存时自动学习商户映射（merchant_map）。
class TransactionPage extends ConsumerStatefulWidget {
  final DateTime? initialDate;
  final AppTransaction? editTx;

  /// 智能识别带来的快捷标签 id（识别卡片命中商户默认标签时）。
  final List<String> prefillTagIds;

  /// 来源标记：'clipboard' 表示本页由智能识别唤起，保存后需学习商户映射。
  final String? pendingSource;

  /// 识别到的商户名（学习 merchant_map 的关键词）。
  final String? pendingMerchant;

  const TransactionPage({
    super.key,
    this.initialDate,
    this.editTx,
    this.prefillTagIds = const [],
    this.pendingSource,
    this.pendingMerchant,
  });

  @override
  ConsumerState<TransactionPage> createState() => _TransactionPageState();
}

class _TransactionPageState extends ConsumerState<TransactionPage> {
  TxType _type = TxType.expense;
  int _amount = 0;
  String? _accountId;
  String? _svId;
  String? _categoryId;
  String? _peerAccountId;
  String? _peerSvId;
  AssetClass? _assetOverride; // 手动调整的资产映射
  late DateTime _date;
  final TextEditingController _noteCtrl = TextEditingController();
  bool _saving = false;

  Future<List<SavingVehicle>>? _svFuture;
  Future<List<SavingVehicle>>? _peerSvFuture;
  Future<List<Category>>? _catFuture;

  bool get _isEdit => widget.editTx != null;

  /// 是否为智能识别唤起的「改一下」模式（预填对象未落库，保存时走普通 insert）。
  bool get _isPrefill =>
      widget.pendingSource != null && widget.pendingSource!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final tx = widget.editTx;
    _date = tx != null
        ? DateUtil.parseHappened(tx.happenedAt)
        : (widget.initialDate ?? DateTime.now());
    if (tx != null) {
      _type = tx.type;
      _amount = tx.amount;
      _accountId = tx.accountId;
      _svId = tx.savingVehicleId;
      _categoryId = tx.categoryId;
      _peerAccountId = tx.peerAccountId;
      _peerSvId = tx.peerSavingVehicleId;
      _noteCtrl.text = tx.note ?? '';
      // 已有流水的映射若与账户默认类别不同，视为用户手动调整过
      _assetOverride = tx.assetClass;
      _svFuture = ref.read(accountRepoProvider).savingVehicles(tx.accountId);
      if (tx.peerAccountId != null) {
        _peerSvFuture =
            ref.read(accountRepoProvider).savingVehicles(tx.peerAccountId!);
      }
    }
  }

  void _loadSv(String accountId) {
    setState(() {
      _svFuture = ref.read(accountRepoProvider).savingVehicles(accountId);
    });
    _svFuture!.then((list) {
      if (list.isNotEmpty && _svId == null) {
        final def = list.firstWhere((s) => s.isDefault, orElse: () => list.first);
        if (mounted) setState(() => _svId = def.id);
      }
    });
  }

  void _loadPeerSv(String accountId) {
    setState(() {
      _peerSvFuture = ref.read(accountRepoProvider).savingVehicles(accountId);
    });
    _peerSvFuture!.then((list) {
      if (list.isNotEmpty && _peerSvId == null) {
        final def = list.firstWhere((s) => s.isDefault, orElse: () => list.first);
        if (mounted) setState(() => _peerSvId = def.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    _catFuture ??= ref.read(accountRepoProvider).categories(_type);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isPrefill ? '确认这笔账单' : (_isEdit ? '编辑记录' : '记一笔')),
        leading: IconButton(
            icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
      ),
      body: accountsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (accounts) {
          // 默认选第一个账户
          if (_accountId == null && accounts.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() => _accountId = accounts.first.id);
                _loadSv(accounts.first.id);
                _loadCategories();
              }
            });
          }
          final autoClass = accounts
              .where((a) => a.id == _accountId)
              .map((a) => a.assetClass)
              .firstOrNull;
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _typeSwitch(),
                      const SizedBox(height: 16),
                      _accountSelector('账户', accounts, _accountId, (id) {
                        if (id == _peerAccountId) {
                          _toast('账户不能与对手账户相同');
                          return;
                        }
                        setState(() {
                          _accountId = id;
                          _svId = null;
                          _assetOverride = null;
                        });
                        _loadSv(id!);
                      }),
                      if (_accountId != null) _svChips(_svFuture, _svId, (id) {
                        setState(() => _svId = id);
                      }),
                      if (autoClass != null)
                        _mappingRow(
                          autoClass,
                          onChanged: (c) => setState(() => _assetOverride = c),
                        ),
                      if (_type == TxType.transfer || _type == TxType.invest)
                        _accountSelector('对手账户', accounts, _peerAccountId, (id) {
                          if (id == _accountId) {
                            _toast('对手账户不能与本账户相同');
                            return;
                          }
                          setState(() {
                            _peerAccountId = id;
                            _peerSvId = null;
                          });
                          _loadPeerSv(id!);
                        }),
                      if (_peerAccountId != null)
                        _svChips(_peerSvFuture, _peerSvId, (id) {
                          setState(() => _peerSvId = id);
                        }),
                      const SizedBox(height: 12),
                      if (_type == TxType.expense || _type == TxType.income)
                        _categoryGrid(),
                      if (_type == TxType.invest)
                        _investHint(),
                      const SizedBox(height: 12),
                      _dateRow(),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _noteCtrl,
                        decoration: const InputDecoration(
                          hintText: '备注（可选）',
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              AmountKeyboard(
                initialFen: _amount,
                onAmountChanged: (v) => setState(() => _amount = v),
                confirmLabel: '保存',
                onConfirm: _save,
              ),
            ],
          );
        },
      ),
    );
  }

  void _loadCategories() {
    setState(() {
      _catFuture = ref.read(accountRepoProvider).categories(_type);
    });
  }

  Widget _typeSwitch() {
    return SegmentedButton<TxType>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: TxType.expense, label: Text('支出')),
        ButtonSegment(value: TxType.income, label: Text('收入')),
        ButtonSegment(value: TxType.transfer, label: Text('转账')),
        ButtonSegment(value: TxType.invest, label: Text('投资')),
      ],
      selected: {_type},
      onSelectionChanged: (s) {
        setState(() {
          _type = s.first;
          _categoryId = null;
        });
        _loadCategories();
      },
    );
  }

  Widget _accountSelector(String label, List<Account> accounts,
      String? selected, ValueChanged<String?> onPick) {
    final name = accounts
        .where((a) => a.id == selected)
        .map((a) => a.name)
        .firstOrNull;
    return InkWell(
      onTap: () => _pickAccount(accounts, selected, onPick),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
        decoration: BoxDecoration(
          color: AppColors.bg2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Text(label, style: const TextStyle(color: AppColors.muted)),
            const Spacer(),
            Text(name ?? '请选择',
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: name == null ? AppColors.muted : AppColors.ink)),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAccount(List<Account> accounts, String? selected,
      ValueChanged<String?> onPick) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('选择账户',
                  style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            ...accounts.map((a) => ListTile(
                  title: Text(a.name),
                  subtitle: Text(a.type.label),
                  trailing: a.id == selected ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(context, a.id),
                )),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked != null) onPick(picked);
  }

  Widget _svChips(Future<List<SavingVehicle>>? future, String? selected,
      ValueChanged<String?> onPick) {
    return FutureBuilder<List<SavingVehicle>>(
      future: future,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final list = snap.data!;
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: list.map((sv) {
              final sel = sv.id == selected;
              return ChoiceChip(
                label: Text(sv.name),
                selected: sel,
                onSelected: (_) => onPick(sv.id),
                selectedColor: AppColors.ink,
                labelStyle: TextStyle(
                    color: sel ? AppColors.surface : AppColors.ink,
                    fontWeight: sel ? FontWeight.w600 : FontWeight.normal),
                backgroundColor: AppColors.bg2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: sel ? BorderSide.none : const BorderSide(color: AppColors.rule),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _categoryGrid() {
    return FutureBuilder<List<Category>>(
      future: _catFuture,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final list = snap.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...list.map((c) {
                  final sel = c.id == _categoryId;
                  return GestureDetector(
                    onLongPress: () => _manageCategory(c),
                    child: ChoiceChip(
                      label: Text(c.name),
                      selected: sel,
                      onSelected: (_) => setState(() => _categoryId = c.id),
                      selectedColor: AppColors.ink,
                      labelStyle: TextStyle(
                          color: sel ? AppColors.surface : AppColors.ink,
                          fontWeight:
                              sel ? FontWeight.w600 : FontWeight.normal),
                      backgroundColor: AppColors.bg2,
                    ),
                  );
                }),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 14),
                  label: const Text('分类', style: TextStyle(fontSize: 12)),
                  onPressed: _createCategory,
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.rule),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text('长按分类可重命名或删除',
                style: TextStyle(fontSize: 10, color: AppColors.muted)),
          ],
        );
      },
    );
  }

  /// 长按分类：重命名 / 删除
  Future<void> _manageCategory(Category c) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('分类「${c.name}」',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.drive_file_rename_outline),
            title: const Text('重命名'),
            onTap: () => Navigator.pop(ctx, 'rename'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppColors.accent),
            title: const Text('删除分类',
                style: TextStyle(color: AppColors.accent)),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted) return;
    if (action == 'rename') await _renameCategory(c);
    if (action == 'delete') await _deleteCategory(c);
  }

  Future<void> _deleteCategory(Category c) async {
    final repo = ref.read(accountRepoProvider);
    final usage = await repo.categoryUsage(c.id);
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除分类「${c.name}」？'),
        content: Text(usage > 0
            ? '该分类下已有 $usage 笔流水，删除后这些流水会变为「未分类」，'
                '金额与账户余额不受影响。'
            : '该分类暂无流水，删除后不可恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('删除', style: TextStyle(color: AppColors.accent))),
        ],
      ),
    );
    if (ok != true) return;
    await repo.deleteCategory(c.id);
    if (_categoryId == c.id) setState(() => _categoryId = null);
    ref.invalidate(allCategoriesProvider);
    _loadCategories();
    _toast('分类已删除');
  }

  Future<void> _createCategory() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _TextInputDialog(
        title: _type == TxType.income ? '新增收入分类' : '新增支出分类',
        hint: '如：宠物 / 副业收入',
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    await ref
        .read(accountRepoProvider)
        .createCategory(name: name.trim(), type: _type);
    ref.invalidate(allCategoriesProvider);
    _loadCategories();
  }

  Future<void> _renameCategory(Category c) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) =>
          _TextInputDialog(title: '重命名分类', initial: c.name, hint: '分类名称'),
    );
    if (name == null || name.trim().isEmpty) return;
    await ref.read(accountRepoProvider).renameCategory(c.id, name.trim());
    ref.invalidate(allCategoriesProvider);
    _loadCategories();
  }

  Widget _investHint() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bg2,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Text(
        '投资买卖：资金从源账户转入对手账户，两类资产金额一减一增，总资产不变。',
        style: TextStyle(fontSize: 13, color: AppColors.muted),
      ),
    );
  }

  /// 资产映射：默认按账户绑定类别自动映射，可手动改成其他类别。
  Widget _mappingRow(AssetClass autoClass,
      {required ValueChanged<AssetClass> onChanged}) {
    final current = _assetOverride ?? autoClass;
    final isManual = current != autoClass;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: AppColors.bg2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('资产映射',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: isManual ? AppColors.ink : AppColors.rule,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    isManual ? '手动' : '自动',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: isManual ? AppColors.surface : AppColors.muted,
                    ),
                  ),
                ),
                const Spacer(),
                if (isManual)
                  GestureDetector(
                    onTap: () => onChanged(autoClass),
                    child: const Text('恢复自动',
                        style: TextStyle(
                            fontSize: 11, color: AppColors.accent)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: AssetClass.values.map((c) {
                final sel = c == current;
                return ChoiceChip(
                  label: Text(c.label),
                  selected: sel,
                  onSelected: (_) => onChanged(c),
                  selectedColor: AppColors.ink,
                  labelStyle: TextStyle(
                      fontSize: 12,
                      color: sel ? AppColors.surface : AppColors.ink,
                      fontWeight: sel ? FontWeight.w600 : FontWeight.normal),
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.rule),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateRow() {
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: _date,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (picked != null) setState(() => _date = picked);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
        decoration: BoxDecoration(
          color: AppColors.bg2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Text('日期', style: TextStyle(color: AppColors.muted)),
            const Spacer(),
            Text(DateUtil.displayDay(_date),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const Icon(Icons.calendar_today, size: 16, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_amount <= 0) {
      _toast('请输入金额');
      return;
    }
    if (_accountId == null) {
      _toast('请选择账户');
      return;
    }
    if ((_type == TxType.transfer || _type == TxType.invest) &&
        _peerAccountId == null) {
      _toast('请选择对手账户');
      return;
    }
    if (_peerAccountId != null && _peerAccountId == _accountId) {
      _toast('对手账户不能与本账户相同');
      return;
    }
    // 支出 / 转出超过账户余额时二次确认（不禁止，允许透支但必须知情）
    if (_type != TxType.income) {
      final balances = await ref.read(accountsWithBalanceProvider.future);
      final acct = balances.where((a) => a.id == _accountId).firstOrNull;
      final available = acct?.balance ?? 0;
      if (available < _amount) {
        if (!mounted) return;
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('余额不足'),
            content: Text('「${acct?.name ?? '该账户'}」当前余额 '
                '${MoneyUtil.format(available)}，本笔 ${MoneyUtil.format(_amount)}，'
                '保存后余额将为 ${MoneyUtil.format(available - _amount)}。确定继续？'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('取消')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('继续保存')),
            ],
          ),
        );
        if (go != true || !mounted) return;
      }
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(txRepoProvider);
      final note = _noteCtrl.text.isEmpty ? null : _noteCtrl.text;
      if (_isPrefill) {
        // 智能识别「改一下」：预填对象未落库，直接按新参数写入。
        await repo.insert(
          type: _type,
          amount: _amount,
          accountId: _accountId!,
          savingVehicleId: _svId,
          categoryId: _categoryId,
          peerAccountId: _peerAccountId,
          peerSavingVehicleId: _peerSvId,
          happenedAt: _date,
          note: note,
          assetClass: _assetOverride,
          source: widget.pendingSource ?? 'clipboard',
          tagIds: widget.prefillTagIds,
        );
      } else if (_isEdit) {
        await repo.replaceLogical(
          widget.editTx!.id,
          type: _type,
          amount: _amount,
          accountId: _accountId!,
          savingVehicleId: _svId,
          categoryId: _categoryId,
          peerAccountId: _peerAccountId,
          peerSavingVehicleId: _peerSvId,
          happenedAt: _date,
          note: note,
          assetClass: _assetOverride,
          source: widget.editTx!.source,
        );
      } else {
        await repo.insert(
          type: _type,
          amount: _amount,
          accountId: _accountId!,
          savingVehicleId: _svId,
          categoryId: _categoryId,
          peerAccountId: _peerAccountId,
          peerSavingVehicleId: _peerSvId,
          happenedAt: _date,
          note: note,
          assetClass: _assetOverride,
        );
      }

      // 智能识别学习：用户改过分类后，按商户名更新 merchant_map，下次自动用。
      if (_isPrefill && widget.pendingMerchant != null) {
        await _learnMerchant(widget.pendingMerchant!, _categoryId);
      }

      _invalidate();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _toast('保存失败：$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 商户学习：把「商户名 → 最终分类」写入 merchant_map（INSERT OR REPLACE）。
  /// 关键词取商户名的归一化短词（去掉括号后缀，如「星巴克(静安寺店)」→「星巴克」）。
  Future<void> _learnMerchant(String merchant, String? categoryId) async {
    final keyword = merchant.split(RegExp(r'[(（]')).first.trim();
    if (keyword.length < 2) return;
    final db = await AppDatabase.instance.db;
    await ClipboardRepository(db).learnMerchant(
      keyword: keyword,
      categoryId: categoryId,
      tagId: null,
    );
  }

  void _invalidate() {
    ref.invalidate(breakdownByBaseProvider);
    ref.invalidate(totalByBaseProvider);
    ref.invalidate(recentTxProvider);
    ref.invalidate(monthTxProvider);
    ref.invalidate(dailyAggProvider);
    ref.invalidate(accountsWithBalanceProvider);
    ref.invalidate(savingVehiclesWithBalanceProvider);
    ref.invalidate(assetBreakdownProvider);
    ref.invalidate(representativeVehiclesProvider);
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }
}

/// 单行文本输入对话框：controller 由自身 State 持有，
/// 避免对话框退出动画期间被提前 dispose。
class _TextInputDialog extends StatefulWidget {
  final String title;
  final String? initial;
  final String? hint;
  const _TextInputDialog({required this.title, this.initial, this.hint});

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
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
        decoration: InputDecoration(hintText: widget.hint, isDense: true),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('取消')),
        TextButton(
            onPressed: () => Navigator.pop(context, _ctrl.text),
            child: const Text('保存')),
      ],
    );
  }
}
