import 'asset_class.dart';

class SavingVehicle {
  final String id;
  final String accountId;
  final String name;
  final String? code; // 预设编码；自定义为 null
  final bool isPreset;
  final AssetClass assetClass;
  final double? annualRate; // 展示用
  final int? termMonths; // 展示用
  final bool investable; // 是否计入可投资金
  final bool isDefault;
  final bool isArchived;
  final String? note;
  final String createdAt;
  final String updatedAt;
  final int? balance; // 运行时：余额视图聚合（分）

  SavingVehicle({
    required this.id,
    required this.accountId,
    required this.name,
    this.code,
    required this.isPreset,
    required this.assetClass,
    this.annualRate,
    this.termMonths,
    required this.investable,
    required this.isDefault,
    required this.isArchived,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.balance,
  });

  factory SavingVehicle.fromMap(Map<String, dynamic> m) => SavingVehicle(
        id: m['id'] as String,
        accountId: m['account_id'] as String,
        name: m['name'] as String,
        code: m['code'] as String?,
        isPreset: (m['is_preset'] as int? ?? 0) == 1,
        assetClass: AssetClass.fromCode(m['asset_class'] as String?),
        annualRate: (m['annual_rate'] as num?)?.toDouble(),
        termMonths: m['term_months'] as int?,
        investable: (m['investable'] as int? ?? 1) == 1,
        isDefault: (m['is_default'] as int? ?? 0) == 1,
        isArchived: (m['is_archived'] as int? ?? 0) == 1,
        note: m['note'] as String?,
        createdAt: m['created_at'] as String,
        updatedAt: m['updated_at'] as String,
        balance: m['balance'] as int?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'account_id': accountId,
        'name': name,
        'code': code,
        'is_preset': isPreset ? 1 : 0,
        'asset_class': assetClass.code,
        'annual_rate': annualRate,
        'term_months': termMonths,
        'investable': investable ? 1 : 0,
        'is_default': isDefault ? 1 : 0,
        'is_archived': isArchived ? 1 : 0,
        'note': note,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}
