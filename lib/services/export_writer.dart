import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:path_provider/path_provider.dart';

/// Writes an export file and returns its absolute path (Android).
///
/// Uses the app-specific external directory when available (visible through
/// a USB connection / file manager under Android/data/<package>/files) and
/// falls back to the private documents directory. No storage permission is
/// required for either location.
Future<String> writeExportFile(String prefix, String content) async {
  if (kIsWeb) {
    throw UnsupportedError('File export works in the Android app, not in the web preview.');
  }
  Directory? dir;
  try {
    dir = await getExternalStorageDirectory();
  } catch (_) {
    dir = null;
  }
  dir ??= await getApplicationDocumentsDirectory();

  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp =
      '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
  final file = File('${dir.path}${Platform.pathSeparator}alkan_${prefix}_$stamp.csv');
  await file.writeAsString(content, flush: true);
  return file.path;
}
