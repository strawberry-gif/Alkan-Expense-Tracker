import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Chrome / web preview: SQLite runs in the browser (WASM + IndexedDB).
/// Needs `dart run sqflite_common_ffi_web:setup` once (see docs/WEB_PREVIEW.md).
void initDatabaseFactory() {
  databaseFactory = databaseFactoryFfiWeb;
}
