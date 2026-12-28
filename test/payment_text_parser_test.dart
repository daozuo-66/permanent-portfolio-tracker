import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/services/payment_text_parser.dart';

/// 支付文本解析器测试。
/// 覆盖 5 个关键场景：
/// 1. 标准微信账单
/// 2. 标准支付宝账单
/// 3. 非支付文本（静默返回 null）
/// 4. 带「商户全称」的详细格式
/// 5. 带时间的完整格式
void main() {
  group('PaymentTextParser', () {
    test('测试点1：标准微信账单', () {
      final result = PaymentTextParser.parse(
        '微信支付 星巴克(静安寺店) ¥32.50 支付成功',
      );
      expect(result, isNotNull);
      expect(result!.amountFen, 3250);
      expect(result.merchant, contains('星巴克'));
      expect(result.channel, 'wechat');
    });

    test('测试点2：标准支付宝账单', () {
      final result = PaymentTextParser.parse(
        '支付宝 淘宝 ¥99.00 交易成功',
      );
      expect(result, isNotNull);
      expect(result!.amountFen, 9900);
      expect(result.merchant, contains('淘宝'));
      expect(result.channel, 'alipay');
    });

    test('测试点3：非支付文本返回 null', () {
      expect(PaymentTextParser.parse('今天天气不错'), isNull);
      expect(PaymentTextParser.parse('¥100 但没有渠道'), isNull);
      expect(PaymentTextParser.parse('微信支付但没有金额'), isNull);
      expect(PaymentTextParser.parse(''), isNull);
    });

    test('测试点4：带「商户全称」的详细格式', () {
      final result = PaymentTextParser.parse(
        '付款金额：¥32.50  商户全称：上海星巴克咖啡有限公司  微信支付',
      );
      expect(result, isNotNull);
      expect(result!.amountFen, 3250);
      expect(result.merchant, '上海星巴克咖啡有限公司');
      expect(result.channel, 'wechat');
    });

    test('测试点5：带时间的完整格式', () {
      final result = PaymentTextParser.parse(
        '微信支付 滴滴打车 ¥25.00  交易时间：2026-12-29 14:32',
      );
      expect(result, isNotNull);
      expect(result!.amountFen, 2500);
      expect(result.merchant, contains('滴滴'));
      expect(result.time.year, 2026);
      expect(result.time.month, 12);
      expect(result.time.day, 29);
      expect(result.time.hour, 14);
      expect(result.time.minute, 32);
    });

    test('边界：千分位金额', () {
      final result = PaymentTextParser.parse(
        '支付宝 京东 ¥1,299.00 交易成功',
      );
      expect(result, isNotNull);
      expect(result!.amountFen, 129900); // ¥1299.00
    });

    test('边界：0 元或负数返回 null', () {
      expect(PaymentTextParser.parse('微信支付 测试 ¥0.00 支付成功'), isNull);
      expect(PaymentTextParser.parse('微信支付 测试 ¥-5.00 支付成功'), isNull);
    });

    test('边界：过长文本（>500 字符）不处理', () {
      final longText = '微信支付 测试 ¥10.00 ${'x' * 500}';
      // 解析器本身不限制长度，由 ClipboardListener 限制
      // 这里只验证解析器对长文本仍能工作
      final result = PaymentTextParser.parse(longText);
      expect(result, isNotNull);
      expect(result!.amountFen, 1000);
    });
  });
}
