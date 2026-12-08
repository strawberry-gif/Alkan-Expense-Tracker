import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

class RigPart {
  final ui.Image image;
  final double x, y, w, h;
  const RigPart(this.image, this.x, this.y, this.w, this.h);
}

class RigEyeSpec {
  final double cx, cy, w, h;
  const RigEyeSpec(this.cx, this.cy, this.w, this.h);
}

/// Decoded cut-out layers of Alkan plus joint pivots, loaded from
/// assets/mascot/rig. Returns null (and the app falls back to the sprite
/// poses) if anything fails to load.
class AlkanRigAssets {
  final double canvasW, canvasH;
  final Map<String, RigPart> parts;
  final List<RigEyeSpec> eyes;
  final Map<String, ({double px, double py})> pivots;
  final double coinX, coinY, coinR;
  final double neckY;
  final int faceColor; // ARGB

  const AlkanRigAssets({
    required this.canvasW,
    required this.canvasH,
    required this.parts,
    required this.eyes,
    required this.pivots,
    required this.coinX,
    required this.coinY,
    required this.coinR,
    required this.neckY,
    required this.faceColor,
  });

  static final Map<String, Future<AlkanRigAssets?>> _cache = {};

  /// [folder] is 'rig' (cheerful rig) or 'rig_warn' (worried rig).
  static Future<AlkanRigAssets?> load({String folder = 'rig'}) =>
      _cache[folder] ??= _load(folder);

  bool get hasSweat => parts.containsKey('sweat');

  static Future<AlkanRigAssets?> _load(String folder) async {
    final _dir = 'assets/mascot/$folder/';
    try {
      final json = jsonDecode(await rootBundle.loadString('${_dir}rig.json'))
          as Map<String, dynamic>;
      final partsJson = json['parts'] as Map<String, dynamic>;
      final parts = <String, RigPart>{};
      for (final e in partsJson.entries) {
        final m = e.value as Map<String, dynamic>;
        final data = await rootBundle.load('$_dir${e.key}.webp');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        parts[e.key] = RigPart(frame.image, (m['x'] as num).toDouble(),
            (m['y'] as num).toDouble(), (m['w'] as num).toDouble(), (m['h'] as num).toDouble());
      }
      double d(Object? v) => (v as num).toDouble();
      final canvas = json['canvas'] as List<dynamic>;
      final pivots = <String, ({double px, double py})>{};
      for (final k in ['brow0', 'brow1', 'ear0', 'ear1', 'mouth', 'arm', 'sweat']) {
        if (!json.containsKey(k)) continue;
        final m = json[k] as Map<String, dynamic>;
        pivots[k] = (px: d(m['px']), py: d(m['py']));
      }
      final eyes = [
        for (final e in json['eyes'] as List<dynamic>)
          RigEyeSpec(d((e as Map)['cx']), d(e['cy']), d(e['w']), d(e['h'])),
      ];
      final face = (json['face'] as List<dynamic>).cast<int>();
      final coin = json['coin'] as Map<String, dynamic>;
      for (final required in [
        'base', 'arm', 'ear0', 'ear1', 'mouth', 'brow0', 'brow1',
        'eye0_sclera', 'eye1_sclera', 'eye0_pupil', 'eye1_pupil',
      ]) {
        if (!parts.containsKey(required)) return null;
      }
      return AlkanRigAssets(
        canvasW: d(canvas[0]),
        canvasH: d(canvas[1]),
        parts: parts,
        eyes: eyes,
        pivots: pivots,
        coinX: d(coin['cx']),
        coinY: d(coin['cy']),
        coinR: d(coin['r']),
        neckY: d((json['neck'] as Map)['py']),
        faceColor: 0xFF000000 | (face[0] << 16) | (face[1] << 8) | face[2],
      );
    } catch (_) {
      _cache.remove(folder); // allow a retry later
      return null;
    }
  }
}
