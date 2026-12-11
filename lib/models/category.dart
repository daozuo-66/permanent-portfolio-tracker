import 'asset_class.dart';

class Category {
  final String id;
  final String name;
  final TxType type; // expense | income（用 TxType 承载，仅取这两个）
  final String? icon;
  final bool isPreset;
  final int sortOrder;
  final String createdAt;

  Category({
    required this.id,
    required this.name,
    required this.type,
    this.icon,
    required this.isPreset,
    required this.sortOrder,
    required this.createdAt,
  });

  factory Category.fromMap(Map<String, dynamic> m) => Category(
        id: m['id'] as String,
        name: m['name'] as String,
        type: TxType.fromCode(m['type'] as String),
        icon: m['icon'] as String?,
        isPreset: (m['is_preset'] as int? ?? 0) == 1,
        sortOrder: m['sort_order'] as int? ?? 0,
        createdAt: m['created_at'] as String,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'type': type.code,
        'icon': icon,
        'is_preset': isPreset ? 1 : 0,
        'sort_order': sortOrder,
        'created_at': createdAt,
      };
}
