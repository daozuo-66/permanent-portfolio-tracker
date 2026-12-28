import 'package:sqflite/sqflite.dart';

/// 剪贴板识别相关的仓储：
/// 1. clipboard_ignored 表：用户点「忽略」的文本哈希，24 小时内不再提示
/// 2. merchant_map 表：商户名 → 默认分类/标签 的映射（内置 + 用户学习）
class ClipboardRepository {
  final DatabaseExecutor db;
  ClipboardRepository(this.db);

  /// 检查这段文本是否已被用户忽略
  Future<bool> isIgnored(String textHash) async {
    final rows = await db.query(
      'clipboard_ignored',
      where: 'text_hash = ?',
      whereArgs: [textHash],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// 用户点「忽略」，写入忽略表
  Future<void> markIgnored(String textHash) async {
    await db.insert(
      'clipboard_ignored',
      {
        'text_hash': textHash,
        'ignored_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// 查商户名对应的默认分类和标签
  /// 返回 null 表示没有内置映射，用通用默认值
  Future<MerchantMap?> lookupMerchant(String merchant) async {
    // 1. 精确匹配优先
    final exact = await db.query(
      'merchant_map',
      where: 'keyword = ?',
      whereArgs: [merchant],
      limit: 1,
    );
    if (exact.isNotEmpty) return MerchantMap.fromMap(exact.first);

    // 2. 模糊匹配：商户名包含关键词（如「星巴克(静安寺店)」含「星巴克」）
    final all = await db.query('merchant_map');
    for (final row in all) {
      final kw = row['keyword'] as String;
      if (merchant.contains(kw)) {
        return MerchantMap.fromMap(row);
      }
    }
    return null;
  }

  /// 用户改过映射，写入学习表（下次自动用）。
  /// 已存在同名关键词则整行替换（INSERT OR REPLACE 语义）。
  Future<void> learnMerchant({
    required String keyword,
    required String? categoryId,
    required String? tagId,
  }) async {
    await db.insert(
      'merchant_map',
      {
        'keyword': keyword,
        'category_id': categoryId,
        'default_tag': tagId,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 按 id 查标签（确认卡片展示用），不存在返回 null。
  Future<QuickTag?> tagById(String tagId) async {
    final rows = await db.query(
      'quick_tags',
      where: 'id = ?',
      whereArgs: [tagId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return QuickTag.fromMap(rows.first);
  }

  /// 绑定流水与标签（多对多），并把标签使用次数 +1。
  Future<void> attachTags(String txId, List<String> tagIds) async {
    for (final tagId in tagIds) {
      await db.insert(
        'transaction_tags',
        {'transaction_id': txId, 'tag_id': tagId},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await db.rawUpdate(
        'UPDATE quick_tags SET usage_count = usage_count + 1 WHERE id = ?',
        [tagId],
      );
    }
  }

  /// 查询某流水已绑定的标签 id 列表（编辑回显用）。
  Future<List<String>> tagIdsOf(String txId) async {
    final rows = await db.query(
      'transaction_tags',
      columns: ['tag_id'],
      where: 'transaction_id = ?',
      whereArgs: [txId],
    );
    return rows.map((r) => r['tag_id'] as String).toList();
  }
}

/// 快捷标签
class QuickTag {
  final String id;
  final String name;
  final String? icon;

  QuickTag({required this.id, required this.name, this.icon});

  factory QuickTag.fromMap(Map<String, dynamic> map) => QuickTag(
        id: map['id'] as String,
        name: map['name'] as String,
        icon: map['icon'] as String?,
      );

  /// 展示文本：☕咖啡
  String get display => icon == null ? name : '$icon$name';
}

/// 商户映射结果
class MerchantMap {
  final String keyword;
  final String? categoryId;
  final String? tagId;

  MerchantMap({
    required this.keyword,
    required this.categoryId,
    required this.tagId,
  });

  factory MerchantMap.fromMap(Map<String, dynamic> map) => MerchantMap(
        keyword: map['keyword'] as String,
        categoryId: map['category_id'] as String?,
        tagId: map['default_tag'] as String?,
      );
}
