import 'asset_class.dart';

class Account {
  final String id;
  final String name;
  final AccountType type;
  final AssetClass assetClass;
  final int initialBalance; // 分
  final bool isArchived;
  final int sortOrder;
  final String? note;
  final String createdAt;
  final String updatedAt;
  final int? balance; // 运行时：余额视图聚合结果（分），非存储字段

  Account({
    required this.id,
    required this.name,
    required this.type,
    required this.assetClass,
    required this.initialBalance,
    required this.isArchived,
    required this.sortOrder,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.balance,
  });

  factory Account.fromMap(Map<String, dynamic> m) => Account(
        id: m['id'] as String,
        name: m['name'] as String,
        type: AccountType.fromCode(m['type'] as String),
        assetClass: AssetClass.fromCode(m['asset_class'] as String?),
        initialBalance: m['initial_balance'] as int,
        isArchived: (m['is_archived'] as int) == 1,
        sortOrder: m['sort_order'] as int? ?? 0,
        note: m['note'] as String?,
        createdAt: m['created_at'] as String,
        updatedAt: m['updated_at'] as String,
        balance: m['balance'] as int?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'type': type.code,
        'asset_class': assetClass.code,
        'initial_balance': initialBalance,
        'is_archived': isArchived ? 1 : 0,
        'sort_order': sortOrder,
        'note': note,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  Account copyWith({
    String? name,
    AccountType? type,
    AssetClass? assetClass,
    int? initialBalance,
    bool? isArchived,
    int? sortOrder,
    String? note,
    int? balance,
  }) =>
      Account(
        id: id,
        name: name ?? this.name,
        type: type ?? this.type,
        assetClass: assetClass ?? this.assetClass,
        initialBalance: initialBalance ?? this.initialBalance,
        isArchived: isArchived ?? this.isArchived,
        sortOrder: sortOrder ?? this.sortOrder,
        note: note ?? this.note,
        createdAt: createdAt,
        updatedAt: DateTime.now().toIso8601String(),
        balance: balance ?? this.balance,
      );
}
