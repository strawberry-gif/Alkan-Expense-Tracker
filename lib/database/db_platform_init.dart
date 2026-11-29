// Picks the right SQLite factory per platform without linking web code into
// the Android build: Android uses the default sqflite factory (no-op).
export 'db_platform_stub.dart' if (dart.library.js_interop) 'db_platform_web.dart';
