import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'payment_text_parser.dart';

/// App 回前台时读剪贴板，识别到支付文本就弹出确认卡片。
/// 设计原则：
/// - 只在 resumed 时读一次，不轮询（省电）
/// - 文本过长（>500 字符）不处理（避免读到无关内容）
/// - 同一段文本 24 小时内只提示一次（去重）
/// - 不匹配支付文本时静默（不打扰用户）
class ClipboardListener with WidgetsBindingObserver {
  /// 识别到支付文本后的回调（通常是弹出底部确认卡片）
  final Future<void> Function(ParsedPayment parsed) onRecognized;

  /// 检查这段文本是否已被用户忽略（24 小时内不重复提示）
  final Future<bool> Function(String textHash) isIgnored;

  ClipboardListener({
    required this.onRecognized,
    required this.isIgnored,
  });

  void attach() {
    WidgetsBinding.instance.addObserver(this);
  }

  void detach() {
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    // 只在 resumed 时读一次
    if (state != AppLifecycleState.resumed) return;

    // 延迟 500ms，等 UI 稳定，避免和启动动画冲突
    await Future.delayed(const Duration(milliseconds: 500));

    try {
      final data = await Clipboard.getData('text/plain');
      final text = data?.text?.trim() ?? '';
      if (text.isEmpty || text.length > 500) return;

      // 去重：同一段文本 24 小时内只提示一次
      final hash = hashText(text);
      if (await isIgnored(hash)) return;

      // 解析
      final parsed = PaymentTextParser.parse(text);
      if (parsed == null) return; // 不匹配支付文本，静默

      // 弹出识别卡片
      await onRecognized(parsed);
    } catch (e) {
      // 剪贴板读取失败不阻断 App，只打日志
      debugPrint('ClipboardListener error: $e');
    }
  }

  /// 简单哈希：前 8 位 hex（足够去重，不用 crypto 包）
  /// 用 FNV-1a 变体，比纯相加抗碰撞更好
  static String hashText(String text) {
    var hash = 0x811c9dc5;
    for (final code in text.codeUnits) {
      hash = (hash ^ code) & 0xFFFFFFFF;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
