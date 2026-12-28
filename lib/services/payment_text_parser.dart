/// 解析后的支付账单信息。
/// 设计对齐 BeeCount 的 BillInfo，但我们用本地正则，不依赖 LLM。
class ParsedPayment {
  /// 金额（分为单位）
  final int amountFen;

  /// 商户名（如「星巴克」「淘宝」）
  final String merchant;

  /// 交易时间（文本里有就用文本里的，没有就用当前时间）
  final DateTime time;

  /// 渠道：'wechat' | 'alipay'
  final String channel;

  /// 原始剪贴板文本（用于去重哈希）
  final String rawText;

  ParsedPayment({
    required this.amountFen,
    required this.merchant,
    required this.time,
    required this.channel,
    required this.rawText,
  });

  /// 金额（元，用于 UI 显示）
  double get amountYuan => amountFen / 100;

  /// 渠道中文名
  String get channelName => channel == 'wechat' ? '微信支付' : '支付宝';

  @override
  String toString() =>
      'ParsedPayment(¥$amountYuan, $merchant, $channelName, $time)';
}

/// 支付文本解析器。
///
/// 支持的微信账单典型格式：
/// - "微信支付 星巴克(静安寺店) ¥32.50 支付成功"
/// - "付款金额：¥32.50  商户全称：上海星巴克咖啡有限公司"
///
/// 支持的支付宝账单典型格式：
/// - "支付宝 星巴克 ¥32.50 交易成功"
/// - "收款方：星巴克  金额：32.50"
///
/// 不匹配支付文本时返回 null（静默，不弹窗）。
class PaymentTextParser {
  // 金额：¥32.50 / ￥32.50 / 32.50 元（支持千分位）
  static final _amountRe = RegExp(
    r'[¥￥]\s*(\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?)',
  );

  // 渠道识别
  static final _wechatRe = RegExp(r'微信支付|微信转账|微信红包');
  static final _alipayRe = RegExp(r'支付宝|蚂蚁|花呗');

  // 商户名：优先匹配「商户全称：XXX」「商家：XXX」「收款方：XXX」
  static final _merchantRe1 = RegExp(
    r'(?:商户全称|商家|收款方|对方|交易对方)[:：]\s*([^\s¥￥\n]+)',
  );

  // 兜底：取 ¥ 前面那一段（如 "星巴克 ¥32.50"）
  static final _merchantRe2 = RegExp(r'([^\s¥￥\n]{2,20})\s*[¥￥]');

  // 时间：12-29 14:32 / 2026-12-29 14:32 / 12月29日 14:32
  static final _timeRe = RegExp(
    r'(\d{4}[-/]\d{1,2}[-/]\d{1,2}\s+\d{1,2}:\d{2})|'
    r'(\d{1,2}[-/]\d{1,2}\s+\d{1,2}:\d{2})|'
    r'(\d{1,2}月\d{1,2}日\s+\d{1,2}:\d{2})',
  );

  /// 解析支付文本。不匹配返回 null。
  static ParsedPayment? parse(String text) {
    // 1. 必须含金额
    final amountMatch = _amountRe.firstMatch(text);
    if (amountMatch == null) return null;

    // 2. 金额转分
    final amountStr = amountMatch.group(1)!.replaceAll(',', '');
    final amountYuan = double.tryParse(amountStr);
    if (amountYuan == null || amountYuan <= 0) return null;
    final amountFen = (amountYuan * 100).round();

    // 3. 渠道（必须是微信或支付宝，否则视为普通文本）
    String channel;
    if (_wechatRe.hasMatch(text)) {
      channel = 'wechat';
    } else if (_alipayRe.hasMatch(text)) {
      channel = 'alipay';
    } else {
      return null;
    }

    // 4. 商户名
    String merchant;
    final m1 = _merchantRe1.firstMatch(text);
    if (m1 != null) {
      merchant = m1.group(1)!;
    } else {
      final m2 = _merchantRe2.firstMatch(text);
      if (m2 != null) {
        merchant = m2.group(1)!;
      } else {
        merchant = '未知商户';
      }
    }

    // 5. 时间（没有就用当前时间）
    final timeMatch = _timeRe.firstMatch(text);
    final time = timeMatch != null
        ? _parseTime(timeMatch.group(0)!)
        : DateTime.now();

    return ParsedPayment(
      amountFen: amountFen,
      merchant: merchant,
      time: time,
      channel: channel,
      rawText: text,
    );
  }

  /// 解析中文/英文时间字符串
  static DateTime _parseTime(String s) {
    final now = DateTime.now();
    // 统一格式：把 / 和 月 日 都换成 -
    var normalized = s
        .replaceAll('/', '-')
        .replaceAll('月', '-')
        .replaceAll('日', '')
        .trim();

    final parts = normalized.split(RegExp(r'[\s-]+'));
    if (parts.length >= 3) {
      // 判断第一个是年份还是月份
      int year, month, day;
      if (parts[0].length == 4) {
        // 2026-12-29 14:32
        year = int.tryParse(parts[0]) ?? now.year;
        month = int.tryParse(parts[1]) ?? 1;
        day = int.tryParse(parts[2]) ?? 1;
      } else {
        // 12-29 14:32 / 12月29日 14:32
        year = now.year;
        month = int.tryParse(parts[0]) ?? 1;
        day = int.tryParse(parts[1]) ?? 1;
      }

      // 找时间部分（含冒号的那段）
      String? timePart;
      for (final p in parts) {
        if (p.contains(':')) {
          timePart = p;
          break;
        }
      }
      if (timePart != null) {
        final hhmm = timePart.split(':');
        final hour = int.tryParse(hhmm[0]) ?? 12;
        final minute = hhmm.length > 1 ? int.tryParse(hhmm[1]) ?? 0 : 0;
        return DateTime(year, month, day, hour, minute);
      }
      return DateTime(year, month, day);
    }
    return now;
  }
}
