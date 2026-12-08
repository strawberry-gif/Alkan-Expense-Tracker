import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../rig/alkan_rig_motion.dart';

/// Alkan 2: a fully vector, layered mascot drawn straight onto the canvas.
///
/// Every part (ears, head, eyes with lids, brows, snout, mouth, arms, belly vault,
/// coin) is its own shape, so any expression is possible: smile/frown, open mouth,
/// blinking, gaze, brows, raised arms. The shapes and numbers mirror
/// `tool/alkan2/design.py`, which renders the same drawing with Skia for previews.
/// Logical canvas: 720 x 720, ground line at y = 655, figure centred at x = 360.
class AlkanV2Painter extends CustomPainter {
  final RigPose pose;

  AlkanV2Painter({required this.pose, required Listenable repaint}) : super(repaint: repaint);

  static const double canvasW = 720;
  static const double canvasH = 720;
  static const Color _ink = Color(0xFF33206B);

  // ── helpers ─────────────────────────────────────────────────────────────
  static Color _c(int rgb, [double a = 1]) =>
      Color.fromRGBO((rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF, a.clamp(0.0, 1.0));

  static ui.Gradient _radial(double cx, double cy, double r, List<(int, double, double)> s) =>
      ui.Gradient.radial(Offset(cx, cy), r, [for (final e in s) _c(e.$1, e.$2)], [for (final e in s) e.$3]);

  static ui.Gradient _linear(double x0, double y0, double x1, double y1, List<(int, double, double)> s) =>
      ui.Gradient.linear(Offset(x0, y0), Offset(x1, y1), [for (final e in s) _c(e.$1, e.$2)], [for (final e in s) e.$3]);

  static Paint _fill(ui.Gradient g) => Paint()
    ..isAntiAlias = true
    ..shader = g;
  static Paint _solid(Color c) => Paint()
    ..isAntiAlias = true
    ..color = c;
  static Paint _stroke(Color c, double w) => Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = c;

  static void _oval(Canvas c, double cx, double cy, double rx, double ry, Paint p) =>
      c.drawOval(Rect.fromLTRB(cx - rx, cy - ry, cx + rx, cy + ry), p);

  // ── static, reusable shaders and paths (all in local coordinates) ──────
  static final ui.Gradient _hs = _radial(235, 190, 360,
      [(0xB99CF7, 1, 0.0), (0x8B5FD9, 1, 0.5), (0x6B40C0, 1, 0.85), (0x552F9F, 1, 1.0)]);
  static final ui.Gradient _bodyShader = _radial(250, 330, 380,
      [(0xB79AF5, 1, 0.0), (0x8B5FD9, 1, 0.45), (0x6A3FBF, 1, 0.8), (0x522C9C, 1, 1.0)]);
  static final Path _body = Path()
    ..moveTo(300, 280)
    ..cubicTo(500, 280, 520, 470, 478, 560)
    ..cubicTo(450, 625, 150, 625, 122, 560)
    ..cubicTo(80, 470, 100, 280, 300, 280)
    ..close();
  static final Path _head = Path()..addOval(const Rect.fromLTRB(95, 95, 505, 425));
  static final Path _vault = Path()..addOval(const Rect.fromLTRB(205, 372, 395, 520));
  static final Path _lid = Path()
    ..moveTo(215, 478)
    ..cubicTo(250, 535, 350, 540, 392, 488)
    ..cubicTo(360, 520, 250, 515, 215, 478);
  static final Path _armShape = Path()
    ..moveTo(-30, -4)
    ..cubicTo(-34, 40, -28, 84, -22, 108)
    ..lineTo(22, 108)
    ..cubicTo(28, 84, 34, 40, 30, -4)
    ..cubicTo(30, -22, -30, -22, -30, -4)
    ..close();

  static Path _earOuter(double sx, double bx, double by) => Path()
    ..moveTo(bx - sx * 58, by + 78)
    ..cubicTo(bx - sx * 40, by - 20, bx + sx * 18, by - 66, bx + sx * 52, by - 56)
    ..cubicTo(bx + sx * 92, by - 44, bx + sx * 92, by + 58, bx + sx * 60, by + 118)
    ..close();
  static Path _earInner(double sx, double bx, double by) => Path()
    ..moveTo(bx - sx * 30, by + 70)
    ..cubicTo(bx - sx * 16, by - 6, bx + sx * 14, by - 34, bx + sx * 38, by - 26)
    ..cubicTo(bx + sx * 62, by - 14, bx + sx * 60, by + 44, bx + sx * 38, by + 84)
    ..close();

  static final Paint _outline = _stroke(_ink.withValues(alpha: 0.55), 5);
  static final Paint _outline45 = _stroke(_ink.withValues(alpha: 0.55), 4.5);
  static final Paint _bodyFill = _fill(_bodyShader);

  // ── entry ───────────────────────────────────────────────────────────────
  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / canvasW, size.height / canvasH);
    canvas.save();
    canvas.translate((size.width - canvasW * s) / 2, size.height - canvasH * s);
    canvas.scale(s);
    _draw(canvas);
    canvas.restore();
  }

  void _draw(Canvas c) {
    final p = pose;
    final open = math.max(0.0, (p.mouth - 0.2) * 1.1);
    final smile = p.smile;

    c.save();
    c.translate(60, 0);
    final sy = 1 + 0.011 * p.breath - 0.03 * p.squash;
    c.translate(300, 655);
    c.scale(1 + (1 - sy) * 0.5, sy);
    c.translate(-300, -655);
    c.translate(0, -p.bounce);

    _shadow(c);
    _legs(c);
    _ear(c, -1, p.earL);
    _ear(c, 1, p.earR);
    _torso(c, p);
    _arm(c, -1, p.armL * 2.2);
    _arm(c, 1, p.arm * 2.2);
    _oval(c, 300, 384, 178, 28,
        _fill(_radial(300, 384, 178, [(0x1B0A4A, 0.40, 0.0), (0x1B0A4A, 0.0, 1.0)])));
    _headGroup(c, p, open, smile);
    c.restore();
  }

  void _shadow(Canvas c) {
    c.save();
    c.translate(300, 655);
    c.scale(1, 0.12);
    c.translate(-300, -655);
    _oval(c, 300, 655, 190, 190, _fill(_radial(300, 655, 190, [(0x000000, 0.22, 0.0), (0x000000, 0.0, 1.0)])));
    c.restore();
  }

  void _legs(Canvas c) {
    for (final lx in const [232.0, 368.0]) {
      final r = RRect.fromRectXY(Rect.fromLTRB(lx - 44, 545, lx + 44, 648), 44, 44);
      c.drawRRect(r, _fill(_linear(lx - 45, 560, lx + 45, 650, [(0x7B4CCB, 1, 0.0), (0x52299B, 1, 1.0)])));
      c.drawRRect(r, _stroke(_ink.withValues(alpha: 0.55), 4));
      _oval(c, lx, 630, 30, 9, _solid(Colors.white.withValues(alpha: 0.10)));
    }
  }

  void _ear(Canvas c, int side, double ang) {
    final sx = side.toDouble();
    final bx = 300 + sx * 128, by = 130.0;
    c.save();
    c.translate(bx, by);
    c.rotate(ang);
    c.translate(-bx, -by);
    final outer = _earOuter(sx, bx, by);
    c.drawPath(outer, _fill(_radial(bx, by, 120, [(0xA27DEB, 1, 0.0), (0x6A3FBF, 1, 1.0)])));
    c.drawPath(outer, _outline45);
    c.drawPath(_earInner(sx, bx, by),
        _fill(_linear(bx, by - 40, bx + sx * 30, by + 80, [(0xF6A8D0, 0.95, 0.0), (0xC27BC8, 0.95, 1.0)])));
    c.restore();
  }

  void _torso(Canvas c, RigPose p) {
    c.drawPath(_body, _bodyFill);
    c.drawPath(_body, _outline);
    c.save();
    c.clipPath(_body, doAntiAlias: true);
    _oval(c, 190, 400, 70, 190, _fill(_radial(190, 400, 190, [(0xFFFFFF, 0.22, 0.0), (0xFFFFFF, 0.0, 1.0)])));
    _oval(c, 470, 500, 60, 150, _fill(_radial(470, 500, 150, [(0x2A0F66, 0.30, 0.0), (0x2A0F66, 0.0, 1.0)])));
    c.restore();

    c.save();
    c.translate(0, 30);
    _oval(c, 300, 450, 140, 128, _fill(_linear(300, 322, 300, 578, [(0xFFF4D8, 1, 0.0), (0xF3D9A2, 1, 1.0)])));
    _oval(c, 300, 450, 140, 128, _stroke(_c(0xC79A4A, 0.45), 3));
    c.drawPath(_vault, _fill(_radial(300, 430, 120, [(0x1E2750, 1, 0.0), (0x0B1024, 1, 1.0)])));
    c.drawPath(_vault, _stroke(_c(0x5B33AA), 7));
    c.drawPath(_lid, _fill(_linear(220, 480, 390, 530, [(0x7C52CF, 1, 0.0), (0x4F2A98, 1, 1.0)])));
    if (p.glow > 0.02) {
      _oval(c, 300, 446, 92, 92,
          _fill(_radial(300, 446, 92, [(0xFFD84D, 0.55 * p.glow, 0.0), (0xFFD84D, 0.0, 1.0)])));
    }
    _oval(c, 300, 446, 80, 80, _fill(_radial(300, 446, 80, [(0xFFE680, 0.35, 0.0), (0xFFD84D, 0.0, 1.0)])));
    _oval(c, 300, 446, 40, 40,
        _fill(_radial(285, 432, 52, [(0xFFF1A8, 1, 0.0), (0xFFD84D, 1, 0.55), (0xE3A524, 1, 1.0)])));
    _oval(c, 300, 446, 40, 40, _stroke(_c(0xB9801C), 3.5));
    _oval(c, 300, 446, 28, 28, _stroke(_c(0xB9801C, 0.6), 2.5));
    c.drawRRect(RRect.fromRectXY(const Rect.fromLTRB(296, 432, 304, 460), 4, 4), _solid(_c(0xB9801C, 0.55)));
    _oval(c, 286, 430, 9, 6, _solid(Colors.white.withValues(alpha: 0.75)));
    c.restore();
  }

  void _arm(Canvas c, int side, double ang) {
    final sx = side.toDouble();
    c.save();
    c.translate(300 + sx * 160, 398);
    c.rotate(ang * sx);
    c.rotate(-sx * 16 * math.pi / 180); // hangs down, slightly outward at rest
    c.drawPath(_armShape, _fill(_linear(-30, 0, 30, 110, [(0xA07BE8, 1, 0.0), (0x5F36B2, 1, 1.0)])));
    c.drawPath(_armShape, _outline45);
    _oval(c, 0, 118, 36, 33, _fill(_radial(-8, 104, 48, [(0xB096F2, 1, 0.0), (0x6A3FBF, 1, 1.0)])));
    _oval(c, 0, 118, 36, 33, _outline45);
    _oval(c, -sx * 30, 112, 13, 16, _fill(_radial(-sx * 30, 108, 18, [(0xA07BE8, 1, 0.0), (0x6A3FBF, 1, 1.0)])));
    _oval(c, -sx * 30, 112, 13, 16, _stroke(_ink.withValues(alpha: 0.55), 4));
    _oval(c, -10, 106, 11, 6, _solid(Colors.white.withValues(alpha: 0.30)));
    c.restore();
  }

  void _headOverlays(Canvas c) {
    _oval(c, 215, 150, 120, 46, _fill(_radial(215, 150, 120, [(0xFFFFFF, 0.30, 0.0), (0xFFFFFF, 0.0, 1.0)])));
    _oval(c, 470, 330, 70, 120, _fill(_radial(470, 330, 120, [(0x2A0F66, 0.26, 0.0), (0x2A0F66, 0.0, 1.0)])));
  }

  void _headGroup(Canvas c, RigPose p, double open, double smile) {
    c.save();
    c.translate(300, 380);
    c.rotate(p.tilt);
    c.translate(-300, -380);
    c.translate(p.lean, p.nod - 26);

    c.drawPath(_head, _fill(_hs));
    c.drawPath(_head, _outline);
    c.save();
    c.clipPath(_head, doAntiAlias: true);
    _headOverlays(c);
    c.restore();

    for (final cx in const [148.0, 452.0]) {
      _oval(c, cx, 322, 40, 26, _fill(_radial(cx, 322, 42, [(0xFF8FB6, p.blush, 0.0), (0xFF8FB6, 0.0, 1.0)])));
    }

    _eye(c, p, 228, p.blinkL);
    _eye(c, p, 372, p.blinkR);
    _snout(c);
    _mouth(c, open, smile);
    _brow(c, 228, p.browL, p.browTiltL, 1);
    _brow(c, 372, p.browR, p.browTiltR, -1);
    _sweat(c, p);
    c.restore();
  }

  void _eye(Canvas c, RigPose p, double ex, double blink) {
    const ey = 240.0, rx = 50.0, ry = 58.0;
    final e = Path()..addOval(Rect.fromLTRB(ex - rx, ey - ry, ex + rx, ey + ry));
    c.drawPath(e, _fill(_radial(ex, ey - 20, 80, [(0xFFFFFF, 1, 0.55), (0xE7E1F5, 1, 1.0)])));
    c.save();
    c.clipPath(e, doAntiAlias: true);
    final gx = p.gazeX * rx * 0.34, gy = p.gazeY * ry * 0.30;
    final ix = ex + gx, iy = ey + gy + 4;
    _oval(c, ix, iy, 31, 34, _fill(_radial(ix - 6, iy - 8, 40, [(0x5A3AA0, 1, 0.0), (0x2A1858, 1, 0.7), (0x160B33, 1, 1.0)])));
    _oval(c, ix + 1, iy + 2, 17, 19, _solid(_c(0x0D0620)));
    _oval(c, ix - 10, iy - 12, 9, 9, _solid(Colors.white));
    _oval(c, ix + 10, iy + 11, 4.5, 4.5, _solid(Colors.white.withValues(alpha: 0.9)));
    _oval(c, ex, ey - ry + 4, rx + 4, 20, _fill(_radial(ex, ey - ry + 4, 60, [(0x4B2A8F, 0.20, 0.0), (0x4B2A8F, 0.0, 1.0)])));
    c.restore();
    c.drawPath(e, _stroke(_ink, 4.5));

    if (blink > 0.01) {
      final cover = ey - ry - 10 + blink * (2 * ry + 22);
      final clip = Path()..addOval(Rect.fromLTRB(ex - rx - 7, ey - ry - 7, ex + rx + 7, ey + ry + 7));
      c.save();
      c.clipPath(clip, doAntiAlias: true);
      c.clipRect(Rect.fromLTRB(ex - rx - 12, ey - ry - 14, ex + rx + 12, cover));
      c.drawRect(Rect.fromLTRB(ex - rx - 12, ey - ry - 14, ex + rx + 12, cover), _fill(_hs));
      _headOverlays(c);
      c.restore();
      if (blink > 0.2) {
        final ly = math.min(cover, ey + 10);
        final lp = Path()
          ..moveTo(ex - rx * 0.82, ly - 2)
          ..quadraticBezierTo(ex, ly + 16, ex + rx * 0.82, ly - 2);
        c.drawPath(lp, _stroke(_ink, 6));
      }
    }
  }

  void _snout(Canvas c) {
    _oval(c, 300, 312, 66, 46, _fill(_linear(300, 270, 300, 360, [(0xCDB2FA, 1, 0.0), (0xA07BE8, 1, 1.0)])));
    _oval(c, 300, 312, 66, 46, _stroke(_ink.withValues(alpha: 0.6), 4.5));
    _oval(c, 282, 296, 24, 9, _solid(Colors.white.withValues(alpha: 0.35)));
    for (final nx in const [278.0, 322.0]) {
      _oval(c, nx, 316, 8.5, 12, _solid(_ink));
    }
  }

  void _mouth(Canvas c, double openIn, double smileIn) {
    final mo = openIn.clamp(0.0, 1.25);
    final sm = smileIn.clamp(-1.0, 1.0);
    const x0 = 300.0, y0 = 372.0;
    final w = 50 + 8 * mo;
    final cornerY = y0 - sm * 13;
    if (mo < 0.12) {
      final mp = Path()
        ..moveTo(x0 - w, cornerY)
        ..quadraticBezierTo(x0, y0 + sm * 16 + 6, x0 + w, cornerY);
      c.drawPath(mp, _stroke(_ink, 6));
      return;
    }
    final depth = 16 + mo * 46;
    final mp = Path()
      ..moveTo(x0 - w, cornerY)
      ..quadraticBezierTo(x0, y0 - 2 + sm * 6 - 8, x0 + w, cornerY)
      ..cubicTo(x0 + w * 0.8, y0 + depth + sm * 8, x0 - w * 0.8, y0 + depth + sm * 8, x0 - w, cornerY)
      ..close();
    c.drawPath(mp, _fill(_linear(x0, y0, x0, y0 + depth, [(0x3A1250, 1, 0.0), (0x220A33, 1, 1.0)])));
    c.save();
    c.clipPath(mp, doAntiAlias: true);
    _oval(c, x0, y0 + depth + 4, w * 0.6, depth * 0.55,
        _fill(_linear(x0, y0 + depth * 0.4, x0, y0 + depth + 10, [(0xFF8EA2, 1, 0.0), (0xF0607F, 1, 1.0)])));
    c.restore();
    c.drawPath(mp, _stroke(_ink, 5));
  }

  void _brow(Canvas c, double cx, double raise, double tilt, int side) {
    c.save();
    c.translate(cx, 160 - raise * 14);
    c.rotate(tilt * 0.35 * side);
    final bp = Path()
      ..moveTo(-36, 6)
      ..quadraticBezierTo(0, -12, 36, 4);
    c.drawPath(bp, _stroke(_ink, 13));
    c.restore();
  }

  void _sweat(Canvas c, RigPose p) {
    if (p.sweat < 0) return;
    final t = p.sweat.clamp(0.0, 1.0);
    final a = math.sin(t * math.pi);
    if (a < 0.02) return;
    const sx = 120.0;
    final sy2 = 235 + t * 40;
    final dp = Path()
      ..moveTo(sx, sy2 - 30)
      ..cubicTo(sx + 26, sy2 + 2, sx + 22, sy2 + 34, sx, sy2 + 34)
      ..cubicTo(sx - 22, sy2 + 34, sx - 26, sy2 + 2, sx, sy2 - 30);
    c.drawPath(dp, _fill(_linear(sx - 20, sy2 - 20, sx + 20, sy2 + 34, [(0xBFEFFF, a, 0.0), (0x4CB8F0, a, 1.0)])));
    c.drawPath(dp, _stroke(_c(0x2678B8, a), 3));
    _oval(c, sx - 8, sy2 + 2, 5, 9, _solid(Colors.white.withValues(alpha: 0.8 * a)));
  }

  @override
  bool shouldRepaint(AlkanV2Painter old) => false; // repaints via the `repaint` listenable
}
