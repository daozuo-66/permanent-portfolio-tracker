import 'dart:convert';

/// 备份内容摘要（解析后、覆盖前展示给用户）
class BackupSummary {
  final String exportedAt;
  final int accounts;
  final int savingVehicles;
  final int transactions;
  final int kellyRecords;
  final Map<String, dynamic> tables;
  const BackupSummary({
    required this.exportedAt,
    required this.accounts,
    required this.savingVehicles,
    required this.transactions,
    required this.kellyRecords,
    required this.tables,
  });
}

/// 备份 JSON 的解析与校验（纯函数，便于单测）。
class BackupCodec {
  static const String appTag = 'yongli_accounting';
  static const int formatVersion = 1;

  /// 必须存在的表（其余按需）
  static const List<String> requiredTables = ['accounts', 'transactions'];

  static BackupSummary parse(String raw) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const FormatException('内容不是合法的 JSON 备份');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('备份格式不正确');
    }
    if (decoded['app'] != appTag) {
      throw const FormatException('这不是永利记账的备份');
    }
    final tables = decoded['tables'];
    if (tables is! Map<String, dynamic>) {
      throw const FormatException('备份缺少数据表内容');
    }
    for (final t in requiredTables) {
      if (tables[t] is! List) {
        throw FormatException('备份缺少「$t」数据');
      }
    }
    int count(String t) => (tables[t] as List?)?.length ?? 0;
    if (count('accounts') == 0) {
      throw const FormatException('备份里没有账户数据，可能已损坏');
    }
    return BackupSummary(
      exportedAt: (decoded['exported_at'] as String?) ?? '未知时间',
      accounts: count('accounts'),
      savingVehicles: count('saving_vehicles'),
      transactions: count('transactions'),
      kellyRecords: count('kelly_records'),
      tables: tables,
    );
  }
}
