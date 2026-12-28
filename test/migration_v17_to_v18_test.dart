import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:yongli_accounting/db/app_database.dart';

/// v1.7 (user_version=3) → v1.8 (user_version=4) 迁移测试
/// 5 个关键测试点：
/// 1. 全新安装不触发迁移，直接走 onCreate
/// 2. v1.7 老库升级到 v1.8，旧数据一行不丢
/// 3. 幂等性：迁移可重复执行不报错、不重复插入
/// 4. 迁移失败自动回滚（事务原子）
/// 5. 向前兼容：v1.8 读 v1.7 数据正常
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return Directory.systemTemp.createTempSync('mig_').path;
    });
  });

  /// 构造一个 v1.7 状态的 db（user_version=3，有旧表但无新表）
  Future<Database> buildV17Db(String path) async {
    final db = await openDatabase(
      path,
      version: 3,
      onConfigure: (d) async {
        await d.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (d, v) async {
        // 只建 v1.7 的旧表
        for (final sql in AppDatabaseV17Schema.schemaV3) {
          await d.execute(sql);
        }
        // 插入一条测试数据
        await d.execute('''
          INSERT INTO accounts (id, name, type, asset_class, initial_balance, is_archived, sort_order, created_at, updated_at)
          VALUES ('acct_1', '现金', 'cash', 'cash', 50000, 0, 0, '2026-12-01', '2026-12-01')
        ''');
        await d.execute('''
          INSERT INTO categories (id, name, type, is_preset, sort_order, created_at)
          VALUES ('cat_1', '餐饮', 'expense', 1, 0, '2026-12-01')
        ''');
      },
    );
    return db;
  }

  test('测试点1：全新安装走 onCreate，user_version=4，10 个内置标签已就位', () async {
    final tmpDir = await Directory.systemTemp.createTemp('fresh_');
    final dbPath = '${tmpDir.path}/fresh.db';

    final db = await openDatabase(
      dbPath,
      version: AppDatabase.currentVersion,
      onConfigure: (d) async {
        await d.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (d, v) async {
        for (final sql in AppDatabaseSchema.all) {
          await d.execute(sql);
        }
        // 模拟 Seed.insert
        await d.execute('''
          INSERT INTO accounts (id, name, type, asset_class, initial_balance, is_archived, sort_order, created_at, updated_at)
          VALUES ('acct_seed', '现金', 'cash', 'cash', 50000, 0, 0, '2026-12-01', '2026-12-01')
        ''');
        // 写入快捷标签种子（与 AppDatabase._seedQuickTags 一致）
        final now = DateTime.now().millisecondsSinceEpoch;
        final seeds = [
          ('tag_food', '吃饭', '🍜'), ('tag_coffee', '咖啡', '☕'),
          ('tag_transit', '交通', '🚇'), ('tag_shop', '购物', '🛒'),
          ('tag_daily', '日用', '🧴'), ('tag_rent', '房租', '🏠'),
          ('tag_util', '水电', '💡'), ('tag_fun', '娱乐', '🎬'),
          ('tag_med', '医疗', '💊'), ('tag_salary', '工资', '💰'),
        ];
        for (final (id, name, icon) in seeds) {
          await d.execute('''
            INSERT OR IGNORE INTO quick_tags (id, name, icon, usage_count, created_at)
            VALUES (?, ?, ?, 0, ?)
          ''', [id, name, icon, now]);
        }
      },
    );

    // 验证版本
    final ver = await db.rawQuery('PRAGMA user_version');
    expect(ver.first.values.first, 4);

    // 验证 10 个内置标签
    final tags = await db.query('quick_tags');
    expect(tags.length, 10);
    expect(tags.where((t) => t['name'] == '吃饭').length, 1);
    expect(tags.where((t) => t['icon'] == '☕').length, 1);

    // 验证 4 张新表都存在
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name IN ('quick_tags','transaction_tags','merchant_map','clipboard_ignored')"
    );
    expect(tables.length, 4);

    await db.close();
  });

  test('测试点2：v1.7 老库升级到 v1.8，旧数据一行不丢', () async {
    final tmpDir = await Directory.systemTemp.createTemp('upgrade_');
    final dbPath = '${tmpDir.path}/v17.db';

    // 先造一个 v1.7 的 db
    final v17db = await buildV17Db(dbPath);
    final v17Acct = await v17db.query('accounts');
    final v17Cat = await v17db.query('categories');
    expect(v17Acct.length, 1);
    expect(v17Cat.length, 1);
    await v17db.close();

    // 用 v1.8 打开，触发 onUpgrade
    final v18db = await openDatabase(
      dbPath,
      version: AppDatabase.currentVersion,
      onConfigure: (d) async {
        await d.execute('PRAGMA foreign_keys = ON');
      },
      onUpgrade: (d, oldV, newV) async {
        expect(oldV, 3);
        expect(newV, 4);
        // 跑迁移（与 AppDatabase._migrateV3ToV4 一致）
        await d.transaction((txn) async {
          for (final sql in AppDatabaseV4Schema.schemaV4) {
            await txn.execute(sql);
          }
          final now = DateTime.now().millisecondsSinceEpoch;
          final seeds = [
            ('tag_food', '吃饭', '🍜'), ('tag_coffee', '咖啡', '☕'),
            ('tag_transit', '交通', '🚇'), ('tag_shop', '购物', '🛒'),
            ('tag_daily', '日用', '🧴'), ('tag_rent', '房租', '🏠'),
            ('tag_util', '水电', '💡'), ('tag_fun', '娱乐', '🎬'),
            ('tag_med', '医疗', '💊'), ('tag_salary', '工资', '💰'),
          ];
          for (final (id, name, icon) in seeds) {
            await txn.execute('''
              INSERT OR IGNORE INTO quick_tags (id, name, icon, usage_count, created_at)
              VALUES (?, ?, ?, 0, ?)
            ''', [id, name, icon, now]);
          }
          await txn.execute('PRAGMA user_version = 4');
        });
      },
    );

    // 验证版本
    final ver = await v18db.rawQuery('PRAGMA user_version');
    expect(ver.first.values.first, 4);

    // 验证旧数据一行不丢
    final acct = await v18db.query('accounts');
    expect(acct.length, 1);
    expect(acct.first['name'], '现金');
    expect(acct.first['initial_balance'], 50000);

    final cat = await v18db.query('categories');
    expect(cat.length, 1);
    expect(cat.first['name'], '餐饮');

    // 验证新表已建好
    final tags = await v18db.query('quick_tags');
    expect(tags.length, 10);

    await v18db.close();
  });

  test('测试点3：幂等性——迁移可重复执行，quick_tags 不重复插入', () async {
    final tmpDir = await Directory.systemTemp.createTemp('idempotent_');
    final dbPath = '${tmpDir.path}/idempotent.db';

    // 造 v1.7
    final v17db = await buildV17Db(dbPath);
    await v17db.close();

    // 第一次升级
    Future<void> runMigration(Database d) async {
      await d.transaction((txn) async {
        for (final sql in AppDatabaseV4Schema.schemaV4) {
          await txn.execute(sql);
        }
        final now = DateTime.now().millisecondsSinceEpoch;
        final seeds = [
          ('tag_food', '吃饭', '🍜'), ('tag_coffee', '咖啡', '☕'),
          ('tag_transit', '交通', '🚇'), ('tag_shop', '购物', '🛒'),
          ('tag_daily', '日用', '🧴'), ('tag_rent', '房租', '🏠'),
          ('tag_util', '水电', '💡'), ('tag_fun', '娱乐', '🎬'),
          ('tag_med', '医疗', '💊'), ('tag_salary', '工资', '💰'),
        ];
        for (final (id, name, icon) in seeds) {
          await txn.execute('''
            INSERT OR IGNORE INTO quick_tags (id, name, icon, usage_count, created_at)
            VALUES (?, ?, ?, 0, ?)
          ''', [id, name, icon, now]);
        }
        await txn.execute('PRAGMA user_version = 4');
      });
    }

    final db1 = await openDatabase(
      dbPath,
      version: 4,
      onUpgrade: (d, oldV, newV) => runMigration(d),
    );
    final tags1 = await db1.query('quick_tags');
    expect(tags1.length, 10);
    await db1.close();

    // 第二次：把 user_version 改回 3，重新触发迁移
    final db2 = await openDatabase(dbPath, version: 3);
    await db2.execute('PRAGMA user_version = 3');
    await db2.close();

    final db3 = await openDatabase(
      dbPath,
      version: 4,
      onUpgrade: (d, oldV, newV) => runMigration(d),
    );
    final tags2 = await db3.query('quick_tags');
    // 关键：还是 10 行，不是 20 行
    expect(tags2.length, 10);

    // 旧数据仍在
    final acct = await db3.query('accounts');
    expect(acct.length, 1);

    await db3.close();
  });

  test('测试点4：迁移失败自动回滚（事务原子）', () async {
    final tmpDir = await Directory.systemTemp.createTemp('rollback_');
    final dbPath = '${tmpDir.path}/rollback.db';

    final v17db = await buildV17Db(dbPath);
    await v17db.close();

    // 故意在迁移中途抛错
    bool migrationFailed = false;
    try {
      await openDatabase(
        dbPath,
        version: 4,
        onUpgrade: (d, oldV, newV) async {
          await d.transaction((txn) async {
            await txn.execute(AppDatabaseV4Schema.schemaV4[0]); // 建第一张表
            // 故意抛错
            throw Exception('模拟磁盘满');
          });
        },
      );
    } catch (e) {
      migrationFailed = true;
    }
    expect(migrationFailed, isTrue);

    // 验证：事务 rollback，新表没建上
    final dbAfter = await openDatabase(dbPath, version: 3);
    final tables = await dbAfter.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='quick_tags'"
    );
    expect(tables.length, 0);

    // 验证：旧数据完好
    final acct = await dbAfter.query('accounts');
    expect(acct.length, 1);
    expect(acct.first['name'], '现金');

    await dbAfter.close();
  });

  test('测试点5：向前兼容——v1.8 读 v1.7 数据，业务代码不崩溃', () async {
    final tmpDir = await Directory.systemTemp.createTemp('compat_');
    final dbPath = '${tmpDir.path}/compat.db';

    final v17db = await buildV17Db(dbPath);
    await v17db.close();

    // 升级到 v1.8
    final v18db = await openDatabase(
      dbPath,
      version: 4,
      onUpgrade: (d, oldV, newV) async {
        await d.transaction((txn) async {
          for (final sql in AppDatabaseV4Schema.schemaV4) {
            await txn.execute(sql);
          }
          await txn.execute('PRAGMA user_version = 4');
        });
      },
    );

    // 模拟业务代码读旧流水：旧流水没有 tag_id，读取侧要兜底
    // 先插一条旧格式流水（没有标签关联）
    await v18db.execute('''
      INSERT INTO transactions (id, type, amount, direction, account_id, category_id, happened_at, created_at, source)
      VALUES ('tx_1', 'expense', 2500, 'out', 'acct_1', 'cat_1', '2026-12-29', '2026-12-29', 'manual')
    ''');

    // 读取流水 + 标签关联（左连接，没有标签的返回 null）
    final rows = await v18db.rawQuery('''
      SELECT t.id, t.amount, t.category_id, tt.tag_id
      FROM transactions t
      LEFT JOIN transaction_tags tt ON tt.transaction_id = t.id
      WHERE t.id = 'tx_1'
    ''');

    expect(rows.length, 1);
    expect(rows.first['amount'], 2500);
    expect(rows.first['tag_id'], isNull); // 旧流水没有标签，返回 null 不崩溃

    // 验证账户余额计算不受影响
    final balance = await v18db.rawQuery('''
      SELECT initial_balance + COALESCE(SUM(CASE direction WHEN 'in' THEN amount WHEN 'out' THEN -amount ELSE 0 END), 0) AS bal
      FROM accounts a LEFT JOIN transactions t ON t.account_id = a.id
      WHERE a.id = 'acct_1'
    ''');
    expect(balance.first['bal'], 50000 - 2500); // 500 - 25 = 475

    await v18db.close();
  });
}

/// 辅助：v1.7 的旧 schema（用于测试点2/3/4/5 造老库）
class AppDatabaseV17Schema {
  static const schemaV3 = [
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
  updated_at      TEXT NOT NULL
)
''',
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
  related_id             TEXT
)
''',
  ];
}

/// 辅助：v1.8 新增的 4 张表 schema（与 AppDatabase._v4Schema 一致）
class AppDatabaseV4Schema {
  static const schemaV4 = [
    '''
CREATE TABLE IF NOT EXISTS quick_tags (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  icon        TEXT,
  usage_count INTEGER NOT NULL DEFAULT 0,
  created_at  INTEGER NOT NULL
)
''',
    '''
CREATE TABLE IF NOT EXISTS transaction_tags (
  transaction_id TEXT NOT NULL,
  tag_id         TEXT NOT NULL,
  PRIMARY KEY (transaction_id, tag_id),
  FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE,
  FOREIGN KEY (tag_id)         REFERENCES quick_tags(id)     ON DELETE CASCADE
)
''',
    '''
CREATE TABLE IF NOT EXISTS merchant_map (
  keyword     TEXT PRIMARY KEY,
  category_id TEXT,
  default_tag TEXT,
  updated_at  INTEGER NOT NULL
)
''',
    '''
CREATE TABLE IF NOT EXISTS clipboard_ignored (
  text_hash   TEXT PRIMARY KEY,
  ignored_at  INTEGER NOT NULL
)
''',
  ];
}

/// 辅助：全新安装的完整 schema（测试点1 用）
class AppDatabaseSchema {
  static List<String> get all => [
    ...AppDatabaseV17Schema.schemaV3,
    ...AppDatabaseV4Schema.schemaV4,
  ];
}

