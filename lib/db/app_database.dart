import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'seed.dart';

/// 本地 SQLite 数据库。严格遵循产品方案 08 章 DDL，user_version = 2。
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _db;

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
      version: 3,
      onConfigure: (database) async {
        await database.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (database, version) async {
        for (final sql in _schema) {
          await database.execute(sql);
        }
        await Seed.insert(database);
      },
      // 建表语句全部为 IF NOT EXISTS，升级时重复执行只补齐缺失的表/视图/索引，
      // 不清空任何已有数据（后续 schema 变更在此基础上追加 ALTER）。
      onUpgrade: (database, oldVersion, newVersion) async {
        for (final sql in _schema) {
          await database.execute(sql);
        }
      },
    );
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
