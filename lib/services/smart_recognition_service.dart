import 'package:flutter/material.dart';

import '../db/app_database.dart';
import '../models/asset_class.dart';
import '../repositories/account_repository.dart';
import '../repositories/clipboard_repository.dart';
import '../repositories/transaction_repository.dart';
import '../services/clipboard_listener.dart';
import '../services/payment_text_parser.dart';
import '../widgets/recognize_sheet.dart';
import '../models/app_transaction.dart';
import '../features/transaction/transaction_page.dart';

/// 智能识别服务：把 ClipboardListener + 解析器 + 仓储 + UI 串起来。
/// 由 AppShell 在 initState 挂载，dispose 时卸载。
class SmartRecognitionService {
  late final ClipboardListener _listener;
  late final ClipboardRepository _clipRepo;
  late final TransactionRepository _txRepo;
  late final AccountRepository _acctRepo;

  /// 用于弹窗的 BuildContext（通常是 AppShell 的 context）
  BuildContext? _context;

  SmartRecognitionService() {
    _clipRepo = ClipboardRepository(AppDatabase.instance as dynamic);
    _txRepo = TransactionRepository();
    _acctRepo = AccountRepository();
  }

  void attach(BuildContext context) {
    _context = context;
    _listener = ClipboardListener(
      isIgnored: (hash) => _clipRepo.isIgnored(hash),
      onRecognized: _handleRecognized,
    );
    _listener.attach();
  }

  void detach() {
    _listener.detach();
  }

  /// 识别到支付文本后的处理流程：
  /// 1. 查商户映射（默认分类/标签）
  /// 2. 自动选微信/支付宝账户
  /// 3. 弹出确认卡片
  Future<void> _handleRecognized(ParsedPayment parsed) async {
    final ctx = _context;
    if (ctx == null) return;

    // 1. 查商户映射
    final merchantMap = await _clipRepo.lookupMerchant(parsed.merchant);
    final tagId = merchantMap?.tagId;

    // 2. 自动选账户：微信支付 → 微信账户；支付宝 → 支付宝账户
    String? accountId;
    String? accountName;
    final accounts = await _acctRepo.accounts();
    if (parsed.channel == 'wechat') {
      final match = accounts.where((a) =>
        a.name.contains('微信') || a.type == AccountType.wechat).firstOrNull;
      if (match != null) {
        accountId = match.id;
        accountName = match.name;
      }
    } else if (parsed.channel == 'alipay') {
      final match = accounts.where((a) =>
        a.name.contains('支付宝') || a.type == AccountType.alipay).firstOrNull;
      if (match != null) {
        accountId = match.id;
        accountName = match.name;
      }
    }
    // 没找到对应账户就用第一个账户（兜底）
    accountId ??= accounts.isNotEmpty ? accounts.first.id : null;
    accountName ??= accounts.isNotEmpty ? accounts.first.name : null;

    if (accountId == null) return; // 没有任何账户，静默

    // 3. 展示标签文案（带 emoji）
    String? tagDisplay;
    if (tagId != null) {
      final tag = await _clipRepo.tagById(tagId);
      tagDisplay = tag?.display;
    }

    // 4. 弹出确认卡片（ mounted 检查）
    if (!ctx.mounted) return;
    await showRecognizeSheet(
      ctx,
      parsed,
      categoryName: null, // 分类名由记账页内展示，卡片只展示标签
      tagName: tagDisplay,
      accountName: accountName,
      onConfirm: () => _confirm(parsed, accountId!, merchantMap?.categoryId, tagId),
      onEdit: () => _edit(ctx, parsed, accountId!, merchantMap?.categoryId, tagId),
      onIgnore: () => _ignore(parsed),
    );
  }

  /// 确认记下：直接写入流水 + 绑定默认标签
  Future<void> _confirm(ParsedPayment parsed, String accountId,
      String? categoryId, String? tagId) async {
    await _txRepo.insert(
      type: TxType.expense,
      amount: parsed.amountFen,
      accountId: accountId,
      categoryId: categoryId,
      happenedAt: parsed.time,
      note: parsed.merchant,
      source: 'clipboard',
      tagIds: tagId != null ? [tagId] : null,
    );
  }

  /// 改一下：跳到记账页编辑模式（预填金额/商户/分类/标签），
  /// 用户保存时走普通 insert（预填对象未落库），并自动学习商户映射。
  Future<void> _edit(BuildContext ctx, ParsedPayment parsed, String accountId,
      String? categoryId, String? tagId) async {
    if (!ctx.mounted) return;
    // 用识别数据构造一个「伪流水」作为预填（不插入数据库）
    final prefill = AppTransaction(
      id: 'pending_clipboard', // 不会真的写入，仅用于预填
      type: TxType.expense,
      amount: parsed.amountFen,
      direction: Direction.output,
      accountId: accountId,
      categoryId: categoryId,
      note: parsed.merchant,
      happenedAt: parsed.time.toIso8601String(),
      createdAt: DateTime.now().toIso8601String(),
      source: 'clipboard',
    );
    await Navigator.push(
      ctx,
      MaterialPageRoute(
        builder: (_) => TransactionPage(
          editTx: prefill,
          prefillTagIds: tagId != null ? [tagId] : const [],
          pendingSource: 'clipboard',
          pendingMerchant: parsed.merchant,
        ),
      ),
    );
  }

  /// 忽略：写入忽略表
  Future<void> _ignore(ParsedPayment parsed) async {
    final hash = ClipboardListener.hashText(parsed.rawText);
    await _clipRepo.markIgnored(hash);
  }
}
