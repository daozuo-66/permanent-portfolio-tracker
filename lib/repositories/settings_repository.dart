import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../utils/kelly_calc.dart';

/// app_settings 键值读写：视图记忆、基数选择、阈值等。
class SettingsRepository {
  static const kTargetRatios = 'target_ratios'; // 四类目标占比，逗号分隔
  static const kDriftThreshold = 'drift_threshold'; // 偏离阈值（百分比）
  static const kKellyDefaultTier = 'kelly_default_tier'; // 凯利默认档位

  /// 默认目标占比（股票/债券/现金/黄金），顺序与 AssetClass.four 一致
  static const List<double> defaultTargetRatios = [25, 25, 25, 25];
  static const double defaultDriftThreshold = 5; // 百分比，0–20
  static const KellyTier defaultKellyTier = KellyTier.half;

  Future<String?> getString(String key) async {
    final db = await AppDatabase.instance.db;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  Future<void> setString(String key, String value) async {
    final db = await AppDatabase.instance.db;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 读取四类目标占比（百分比），非法则回退默认。
  Future<List<double>> getTargetRatios() async {
    final v = await getString(kTargetRatios);
    if (v == null) return List.of(defaultTargetRatios);
    final parts = v.split(',');
    if (parts.length != 4) return List.of(defaultTargetRatios);
    final nums = parts.map((e) => double.tryParse(e.trim())).toList();
    if (nums.any((e) => e == null)) return List.of(defaultTargetRatios);
    final list = nums.cast<double>();
    // 容忍和不为 100 的脏数据：调用方 set 时已校验，此处仅兜底不崩
    return list;
  }

  /// 写入四类目标占比。调用方须保证长度 4、每项 ≥0、和 = 100。
  Future<void> setTargetRatios(List<double> ratios) async {
    assert(ratios.length == 4);
    assert(ratios.every((r) => r >= 0));
    await setString(
        kTargetRatios, ratios.map((r) => r.toString()).join(','));
  }

  /// 读取偏离阈值（百分比），越界则回退默认 5。
  Future<double> getDriftThreshold() async {
    final v = await getString(kDriftThreshold);
    final n = v == null ? null : double.tryParse(v);
    if (n == null || n < 0 || n > 20) return defaultDriftThreshold;
    return n;
  }

  /// 写入偏离阈值。调用方须保证 0 ≤ t ≤ 20。
  Future<void> setDriftThreshold(double t) async {
    assert(t >= 0 && t <= 20);
    await setString(kDriftThreshold, t.toString());
  }

  /// 读取凯利默认档位，非法则回退默认（半凯利）。
  Future<KellyTier> getKellyDefaultTier() async {
    final v = await getString(kKellyDefaultTier);
    return KellyTier.values.firstWhere(
      (t) => t.name == v,
      orElse: () => defaultKellyTier,
    );
  }

  /// 写入凯利默认档位。
  Future<void> setKellyDefaultTier(KellyTier tier) async {
    await setString(kKellyDefaultTier, tier.name);
  }
}
