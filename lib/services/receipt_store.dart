import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import 'package:path_provider/path_provider.dart';

import '../database/sqlite_database.dart';

/// Receipt photos for expenses. Files are copied into the app's private
/// documents folder (downscaled by the picker) and linked by the expense's
/// client UUID, so they survive edits and never touch synced columns.
class ReceiptStore {
  ReceiptStore._();

  static final SQLiteDatabase _sql = SQLiteDatabase();

  /// Opens the camera or gallery. Returns a temporary file path, or null
  /// when cancelled or unavailable.
  static Future<String?> pick(ImageSource source) async {
    try {
      final x = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
      return x?.path;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pathFor(String txnUuid) async {
    try {
      final db = await _sql.database;
      final rows = await db.query('receipts',
          where: 'txn_uuid = ?', whereArgs: [txnUuid], limit: 1);
      if (rows.isEmpty) return null;
      final p = rows.first['path'] as String;
      return File(p).existsSync() ? p : null;
    } catch (_) {
      return null;
    }
  }

  /// Copies [sourcePath] into private storage and links it to [txnUuid],
  /// replacing (and deleting) any earlier receipt.
  static Future<void> attach(String txnUuid, String sourcePath) async {
    final old = await pathFor(txnUuid);
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/receipts');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final dest = '${dir.path}/${txnUuid}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(sourcePath).copy(dest);
    final db = await _sql.database;
    await db.insert(
      'receipts',
      {'txn_uuid': txnUuid, 'path': dest, 'created_at': DateTime.now().toIso8601String()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (old != null && old != dest) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
  }

  static Future<void> remove(String txnUuid) async {
    final old = await pathFor(txnUuid);
    final db = await _sql.database;
    await db.delete('receipts', where: 'txn_uuid = ?', whereArgs: [txnUuid]);
    if (old != null) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
  }
}
