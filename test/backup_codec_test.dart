import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/utils/backup_codec.dart';

String goodJson() => jsonEncode({
      'app': BackupCodec.appTag,
      'format': BackupCodec.formatVersion,
      'exported_at': '2026-12-12T10:00:00',
      'tables': {
        'accounts': [
          {'id': 'a1', 'name': '招商银行'}
        ],
        'saving_vehicles': [
          {'id': 'sv1'},
          {'id': 'sv2'},
        ],
        'transactions': [
          {'id': 't1'},
          {'id': 't2'},
          {'id': 't3'},
        ],
        'kelly_records': [
          {'id': 'k1'}
        ],
      },
    });

void main() {
  test('合法备份可解析出统计数量', () {
    final s = BackupCodec.parse(goodJson());
    expect(s.accounts, 1);
    expect(s.savingVehicles, 2);
    expect(s.transactions, 3);
    expect(s.kellyRecords, 1);
    expect(s.exportedAt, '2026-12-12T10:00:00');
    expect(s.tables.containsKey('accounts'), isTrue);
  });

  test('非 JSON 内容报错', () {
    expect(() => BackupCodec.parse('这不是备份'),
        throwsA(isA<FormatException>()));
  });

  test('其他应用或缺少数据表时报错', () {
    expect(
        () => BackupCodec.parse(jsonEncode({'app': 'other', 'tables': {}})),
        throwsA(isA<FormatException>()));
    expect(
        () => BackupCodec.parse(jsonEncode(
            {'app': BackupCodec.appTag, 'tables': <String, dynamic>{}})),
        throwsA(isA<FormatException>()));
  });

  test('账户为空视为损坏备份', () {
    final map = jsonDecode(goodJson()) as Map<String, dynamic>;
    (map['tables'] as Map<String, dynamic>)['accounts'] = [];
    expect(() => BackupCodec.parse(jsonEncode(map)),
        throwsA(isA<FormatException>()));
  });
}
