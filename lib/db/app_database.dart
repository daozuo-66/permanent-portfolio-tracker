import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'seed.dart';

/// 本地 SQLite 数据库。严格遵循产品方案 08 章 DDL。
/// 当前 user_version = 4（v1.8 新增快捷标签系统）。
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _db;

  /// 当前 schema 版本。改动时必须同步：
  /// 1. version 参数
  /// 2. _migrateV3ToV4 等迁移函数
  /// 3. PRAGMA user_version
  static const int currentVersion = 4;

  Future<Database> get db async => _db ??= await _open();

  Future<Database> _open() async {
    String path;
    if (kIsWeb) {
      // web 端 sqflite_common_ffi_web 将数据存入 IndexedDB，path 仅作名称
      path = 'yongli_accounting.db';
    } else {
      final dir = await getApplicationDocumentsDirectory();
      path = p.join(dir.path, 'yongli_accounting.db');
    }
    return openDatabase(
      path,
      version: currentVersion,
      onConfigure: (database) async {
        await database.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (database, version) async {
        // 全新安装：旧表 + v1.8 新表一起建
        for (final sql in _schema) {
          await database.execute(sql);
        }
        for (final sql in _v4Schema) {
          await database.execute(sql);
        }
        await Seed.insert(database);
        // 全新安装也要写入快捷标签种子
        await _seedQuickTags(database);
      },
      // 版本链按序跑：for (v = oldVersion+1..newVersion) switch(v)
      // 不用 else-if 链，避免多版本连续升级时漏跑某段
      onUpgrade: (database, oldVersion, newVersion) async {
        for (int v = oldVersion + 1; v <= newVersion; v++) {
          switch (v) {
            case 4:
              await _migrateV3ToV4(database, dbPath: path);
              break;
            // 未来 v1.9 → 5、v2.0 → 6 在这里继续 case
            default:
              debugPrint('未知迁移目标版本: $v');
          }
        }
      },
      onDowngrade: (database, oldVersion, newVersion) async {
        // 降级不允许，直接抛错避免数据错乱
        throw StateError('不支持从 v$oldVersion 降级到 v$newVersion');
      },
    );
  }

  /// v1.7 (user_version=3) → v1.8 (user_version=4) 迁移
  /// 变更点：新增 4 张表（quick_tags / transaction_tags / merchant_map / clipboard_ignored）
  /// 设计：只增不删 + 事务原子 + 幂等可重入 + 先备份再迁移
  static Future<void> _migrateV3ToV4(Database db, {String? dbPath}) async {
    // ===== ① 先物理备份整个 db 文件（仅非 web 端）=====
    if (!kIsWeb && dbPath != null) {
      try {
        final originalFile = File(dbPath);
        if (await originalFile.exists()) {
          final dir = await getApplicationDocumentsDirectory();
          final backupDir = Directory(p.join(dir.path, 'backup'));
          if (!await backupDir.exists()) {
            await backupDir.create(recursive: true);
          }
          final ts = DateTime.now()
              .toIso8601String()
              .replaceAll(':', '')
              .split('.')[0];
          final backupFile = File(p.join(backupDir.path, 'v1.7_$ts.db'));
          await originalFile.copy(backupFile.path);
          debugPrint('已备份旧数据库到 ${backupFile.path}');
        }
      } catch (e) {
        // 备份失败不阻断迁移，但打日志
        debugPrint('备份旧数据库失败（不阻断迁移）: $e');
      }
    }

    // ===== ② 整个迁移包在事务里 =====
    await db.transaction((txn) async {
      // 新建表（全部 IF NOT EXISTS，幂等）
      for (final sql in _v4Schema) {
        await txn.execute(sql);
      }
      // 写入 10 个内置快捷标签（INSERT OR IGNORE，幂等）
      await _seedQuickTags(txn);
      // 提升 user_version
      await txn.execute('PRAGMA user_version = $currentVersion');
    });
    debugPrint('v1.7 → v1.8 迁移完成');
  }

  /// v1.8 新增的 4 张表（仅在迁移时执行，全新安装也走 onCreate）
  static const List<String> _v4Schema = [
    // 快捷标签表：内置 10 个 + 用户自定义
    '''
CREATE TABLE IF NOT EXISTS quick_tags (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  icon        TEXT,
  usage_count INTEGER NOT NULL DEFAULT 0,
  created_at  INTEGER NOT NULL
)
''',
    // 流水 ↔ 标签 关联表（多对多）
    // ON DELETE CASCADE：删流水或删标签时自动清理关联
    '''
CREATE TABLE IF NOT EXISTS transaction_tags (
  transaction_id TEXT NOT NULL,
  tag_id         TEXT NOT NULL,
  PRIMARY KEY (transaction_id, tag_id),
  FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE,
  FOREIGN KEY (tag_id)         REFERENCES quick_tags(id)     ON DELETE CASCADE
)
''',
    // 商户名 → 分类映射表（内置 + 用户学习）
    '''
CREATE TABLE IF NOT EXISTS merchant_map (
  keyword     TEXT PRIMARY KEY,
  category_id TEXT,
  default_tag TEXT,
  updated_at  INTEGER NOT NULL
)
''',
    // 剪贴板忽略表（同一文本 24 小时内只提示一次）
    '''
CREATE TABLE IF NOT EXISTS clipboard_ignored (
  text_hash   TEXT PRIMARY KEY,
  ignored_at  INTEGER NOT NULL
)
''',
  ];

  /// 10 个内置快捷标签种子（幂等：INSERT OR IGNORE）
  static Future<void> _seedQuickTags(DatabaseExecutor db) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final seeds = <(String, String, String)>[
      ('tag_food',    '吃饭', '🍜'),
      ('tag_coffee',  '咖啡', '☕'),
      ('tag_transit', '交通', '🚇'),
      ('tag_shop',    '购物', '🛒'),
      ('tag_daily',   '日用', '🧴'),
      ('tag_rent',    '房租', '🏠'),
      ('tag_util',    '水电', '💡'),
      ('tag_fun',     '娱乐', '🎬'),
      ('tag_med',     '医疗', '💊'),
      ('tag_salary',  '工资', '💰'),
    ];
    for (final (id, name, icon) in seeds) {
      await db.execute('''
        INSERT OR IGNORE INTO quick_tags (id, name, icon, usage_count, created_at)
        VALUES (?, ?, ?, 0, ?)
      ''', [id, name, icon, now]);
    }

    // 内置商户映射种子：商户名 → 默认分类 + 默认标签
    // 分类 ID 用占位符（cat_food 等），实际运行时由 Seed 表的分类 ID 替换
    // 这里先存关键词 + 默认标签，分类映射在首次识别时动态查
    final merchantSeeds = <(String, String)>[
      ('星巴克', 'tag_coffee'),
      ('瑞幸',   'tag_coffee'),
      ('咖啡',   'tag_coffee'),
      ('美团',   'tag_food'),
      ('饿了么', 'tag_food'),
      ('肯德基', 'tag_food'),
      ('滴滴',   'tag_transit'),
      ('高德',   'tag_transit'),
      ('地铁',   'tag_transit'),
      ('京东',   'tag_shop'),
      ('淘宝',   'tag_shop'),
      ('天猫',   'tag_shop'),
      ('罗森',   'tag_daily'),
      ('全家',   'tag_daily'),
    ];
    for (final (keyword, tagId) in merchantSeeds) {
      await db.execute('''
        INSERT OR IGNORE INTO merchant_map (keyword, category_id, default_tag, updated_at)
        VALUES (?, NULL, ?, ?)
      ''', [keyword, tagId, now]);
    }
  }

  /// 8 张表 + 2 个余额视图，严格对齐方案 DDL。
  static const List<String> _schema = [
    // 1. 账户
    '''
CREATE TABLE IF NOT EXISTS accounts (
  id              TEXT PRIMARY KEY,
  name            TEXT NOT NULL,
  type            TEXT NOT NULL,
  asset_class     TEXT NOT NULL,
  initial_balance INTEGER NOT NULL DEFAULT 0,
  is_archived     INTEGER NOT NULL DEFAULT 0,
  sort_order      INTEGER NOT NULL DEFAULT 0,
  note            TEXT,
  created_at      TEXT NOT NULL,
  updated_at      TEXT NOT NULL
)
''',
    // 2. 储蓄方式
    '''
CREATE TABLE IF NOT EXISTS saving_vehicles (
  id              TEXT PRIMARY KEY,
  account_id      TEXT NOT NULL,
  name            TEXT NOT NULL,
  code            TEXT,
  is_preset       INTEGER NOT NULL DEFAULT 0,
  asset_class     TEXT NOT NULL DEFAULT 'cash',
  annual_rate     REAL,
  term_months     INTEGER,
  investable      INTEGER NOT NULL DEFAULT 1,
  is_default      INTEGER NOT NULL DEFAULT 0,
  is_archived     INTEGER NOT NULL DEFAULT 0,
  note            TEXT,
  created_at      TEXT NOT NULL,
  updated_at      TEXT NOT NULL,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
)
''',
    'CREATE INDEX IF NOT EXISTS idx_sv_account ON saving_vehicles(account_id)',
    // 3. 收支分类
    '''
CREATE TABLE IF NOT EXISTS categories (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  type        TEXT NOT NULL,
  icon        TEXT,
  is_preset   INTEGER NOT NULL DEFAULT 0,
  sort_order  INTEGER NOT NULL DEFAULT 0,
  created_at  TEXT NOT NULL
)
''',
    // 4. 交易流水（不可变，余额由聚合派生）
    '''
CREATE TABLE IF NOT EXISTS transactions (
  id                     TEXT PRIMARY KEY,
  type                   TEXT NOT NULL,
  amount                 INTEGER NOT NULL,
  direction              TEXT NOT NULL,
  account_id             TEXT NOT NULL,
  saving_vehicle_id      TEXT,
  category_id            TEXT,
  asset_class            TEXT,
  peer_account_id        TEXT,
  peer_saving_vehicle_id TEXT,
  note                   TEXT,
  happened_at            TEXT NOT NULL,
  created_at             TEXT NOT NULL,
  source                 TEXT NOT NULL DEFAULT 'manual',
  related_id             TEXT,
  FOREIGN KEY (account_id)             REFERENCES accounts(id),
  FOREIGN KEY (saving_vehicle_id)      REFERENCES saving_vehicles(id),
  FOREIGN KEY (category_id)            REFERENCES categories(id),
  FOREIGN KEY (peer_account_id)        REFERENCES accounts(id),
  FOREIGN KEY (peer_saving_vehicle_id) REFERENCES saving_vehicles(id)
)
''',
    'CREATE INDEX IF NOT EXISTS idx_tx_account   ON transactions(account_id)',
    'CREATE INDEX IF NOT EXISTS idx_tx_sv        ON transactions(saving_vehicle_id)',
    'CREATE INDEX IF NOT EXISTS idx_tx_happened  ON transactions(happened_at)',
    'CREATE INDEX IF NOT EXISTS idx_tx_type      ON transactions(type)',
    // 5. 调仓执行记录（后续迭代用，MVP 预留空表）
    '''
CREATE TABLE IF NOT EXISTS rebalance_executions (
  id              TEXT PRIMARY KEY,
  base_type       TEXT NOT NULL,
  base_amount     INTEGER NOT NULL,
  threshold       REAL NOT NULL,
  target_ratio    TEXT NOT NULL,
  before_snapshot TEXT NOT NULL,
  plan            TEXT NOT NULL,
  executed_at     TEXT NOT NULL,
  synced_tx_ids   TEXT
)
''',
    // 6. 凯利计算历史（后续迭代用，MVP 预留空表）
    '''
CREATE TABLE IF NOT EXISTS kelly_records (
  id               TEXT PRIMARY KEY,
  p                REAL NOT NULL,
  b                REAL NOT NULL,
  f_full           REAL,
  f_half           REAL,
  f_third          REAL,
  recommended      TEXT NOT NULL,
  base_amount      INTEGER,
  suggested_amount INTEGER,
  note             TEXT,
  happened_at      TEXT NOT NULL
)
''',
    // 7. 每日资产快照
    '''
CREATE TABLE IF NOT EXISTS daily_snapshots (
  date        TEXT PRIMARY KEY,
  total_assets INTEGER NOT NULL,
  equity      INTEGER NOT NULL,
  bond        INTEGER NOT NULL,
  cash        INTEGER NOT NULL,
  gold        INTEGER NOT NULL,
  liability   INTEGER NOT NULL,
  investable  INTEGER NOT NULL,
  created_at  TEXT NOT NULL
)
''',
    // 8. 键值配置
    '''
CREATE TABLE IF NOT EXISTS app_settings (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
)
''',
    // 8.1 周期记账规则（房租、工资等每月固定项目）
    '''
CREATE TABLE IF NOT EXISTS recurring_rules (
  id                    TEXT PRIMARY KEY,
  name                  TEXT NOT NULL,
  type                  TEXT NOT NULL,
  amount                INTEGER NOT NULL,
  account_id            TEXT NOT NULL,
  saving_vehicle_id     TEXT,
  category_id           TEXT,
  peer_account_id       TEXT,
  peer_saving_vehicle_id TEXT,
  day_of_month          INTEGER NOT NULL,
  enabled               INTEGER NOT NULL DEFAULT 1,
  last_run              TEXT,
  created_at            TEXT NOT NULL
)
''',
    // 8.2 分类月度预算
    '''
CREATE TABLE IF NOT EXISTS category_budgets (
  category_id TEXT PRIMARY KEY,
  amount      INTEGER NOT NULL,
  updated_at  TEXT NOT NULL
)
''',
    // 9. 余额视图：账户余额由流水聚合派生
    '''
CREATE VIEW IF NOT EXISTS v_account_balance AS
SELECT a.id AS account_id, a.name, a.asset_class, a.is_archived,
       a.initial_balance
       + COALESCE(SUM(CASE t.direction WHEN 'in' THEN t.amount
                                       WHEN 'out' THEN -t.amount ELSE 0 END), 0) AS balance
FROM accounts a
LEFT JOIN transactions t ON t.account_id = a.id
GROUP BY a.id
''',
    // 10. 余额视图：储蓄方式余额由流水聚合派生，默认储蓄方式承接账户初始余额
    '''
CREATE VIEW IF NOT EXISTS v_saving_balance AS
SELECT sv.id AS saving_vehicle_id, sv.account_id, sv.name, sv.asset_class,
       sv.investable, sv.is_default, sv.is_archived,
       COALESCE(SUM(CASE t.direction WHEN 'in' THEN t.amount
                                       WHEN 'out' THEN -t.amount ELSE 0 END), 0)
       + CASE WHEN sv.is_default = 1 THEN COALESCE(a.initial_balance, 0) ELSE 0 END AS balance
FROM saving_vehicles sv
JOIN accounts a ON a.id = sv.account_id
LEFT JOIN transactions t ON t.saving_vehicle_id = sv.id
GROUP BY sv.id
''',
  ];
}
