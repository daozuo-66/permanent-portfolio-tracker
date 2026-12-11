import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web 端使用 WASM 版 SQLite（数据存 IndexedDB）；原生端走默认 sqflite factory。
  // 用 NoWebWorker 工厂：仅需 sqlite3.wasm，主线程加载，避开 web worker 编译依赖。
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWebNoWebWorker;
  }
  runApp(const ProviderScope(child: YongliApp()));
}
