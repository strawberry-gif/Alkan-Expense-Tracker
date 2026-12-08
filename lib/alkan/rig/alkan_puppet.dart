import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../alkan_reactor.dart';
import 'alkan_rig_assets.dart';
import 'alkan_rig_motion.dart';

/// Draws Alkan from his cut-out layers. Every frame the body is bent with a
/// deformation field (head sway / tilt / nod, breathing, squash & bounce) and
/// each part moves about its own pivot: pupils slide inside the eyes, lids
/// close, brows and ears rotate, the mouth opens and the arm swings from the
/// shoulder.
class AlkanPuppetPainter extends CustomPainter {
  final AlkanRigAssets rig;
  final RigPose pose;

  AlkanPuppetPainter({required this.rig, required this.pose, required Listenable repaint})
      : super(repaint: repaint);

  static const _strip = 10.0;

  double get _w => rig.canvasW;
  double get _h => rig.canvasH;

  double _weight(double y) {
    final bottom = rig.neckY + 50;
    final t = ((bottom - y) / (bottom - 10)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  double get _sy => 1 + 0.011 * pose.breath - 0.03 * pose.squash;

  /// Maps a rest-pose point to its current position.
  Offset field(double x, double y) {
    final wt = _weight(y);
    final dx = (pose.lean + pose.tilt * (rig.neckY - y)) * wt;
    final bottom = _h - 8;
    final sy = _sy;
    final sx = 1 + (1 - sy) * 0.5;
    final cx = _w / 2;
    final ny = bottom - (bottom - y) * sy + pose.nod * wt - pose.bounce;
    final nx = cx + (x - cx) * sx + dx;
    return Offset(nx, ny);
  }

  double _headRot(double y) => pose.tilt * _weight(y);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / _w, size.height / _h);
    canvas.save();
    canvas.translate((size.width - _w * s) / 2, size.height - _h * s);
    canvas.scale(s);

    final paint = Paint()
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium;

    _drawBase(canvas, paint);
    _drawArm(canvas, paint);
    _drawEars(canvas, paint);
    _drawMouth(canvas, paint);
    for (var i = 0; i < rig.eyes.length; i++) {
      _drawEye(canvas, paint, i);
    }
    _drawSweat(canvas, paint);
    _drawBrows(canvas, paint);
    _drawGlow(canvas);
    canvas.restore();
  }

  void _drawBase(Canvas canvas, Paint paint) {
    final base = rig.parts['base']!;
    for (var y0 = 0.0; y0 < _h; y0 += _strip) {
      final y1 = math.min(y0 + _strip, _h);
      final ym = (y0 + y1) / 2;
      final tl = field(0, y0), tr = field(_w, y0);
      final bl = field(0, y1);
      final xm = field(0, ym).dx;
      final xr = field(_w, ym).dx;
      final dst = Rect.fromLTRB(xm, math.min(tl.dy, tr.dy), xr, bl.dy + 0.8);
      canvas.drawImageRect(base.image, Rect.fromLTWH(0, y0, _w, y1 - y0), dst, paint);
    }
  }

  void _drawPart(Canvas canvas, Paint paint, RigPart part, Offset pivot,
      {double rotation = 0, double scaleY = 1, Offset extra = Offset.zero}) {
    final p = field(pivot.dx, pivot.dy) + extra;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(rotation + _headRot(pivot.dy));
    canvas.scale(1, scaleY);
    canvas.translate(-pivot.dx, -pivot.dy);
    canvas.drawImageRect(
        part.image,
        Rect.fromLTWH(0, 0, part.image.width.toDouble(), part.image.height.toDouble()),
        Rect.fromLTWH(part.x, part.y, part.w, part.h),
        paint);
    canvas.restore();
  }

  void _drawArm(Canvas canvas, Paint paint) {
    final pv = rig.pivots['arm']!;
    _drawPart(canvas, paint, rig.parts['arm']!, Offset(pv.px, pv.py), rotation: pose.arm);
  }

  void _drawEars(Canvas canvas, Paint paint) {
    for (var i = 0; i < 2; i++) {
      final pv = rig.pivots['ear$i']!;
      _drawPart(canvas, paint, rig.parts['ear$i']!, Offset(pv.px, pv.py),
          rotation: i == 0 ? pose.earL : pose.earR);
    }
  }

  void _drawMouth(Canvas canvas, Paint paint) {
    final pv = rig.pivots['mouth']!;
    _drawPart(canvas, paint, rig.parts['mouth']!, Offset(pv.px, pv.py),
        scaleY: pose.mouth.clamp(0.15, 1.3));
  }

  void _drawBrows(Canvas canvas, Paint paint) {
    for (var i = 0; i < 2; i++) {
      final pv = rig.pivots['brow$i']!;
      final raise = i == 0 ? pose.browL : pose.browR;
      final tilt = i == 0 ? pose.browTiltL : -pose.browTiltR;
      _drawPart(canvas, paint, rig.parts['brow$i']!, Offset(pv.px, pv.py),
          rotation: tilt * 0.3, extra: Offset(0, -raise * 9));
    }
  }

  void _drawEye(Canvas canvas, Paint paint, int i) {
    final e = rig.eyes[i];
    final center = field(e.cx, e.cy);
    final blink = (i == 0 ? pose.blinkL : pose.blinkR).clamp(0.0, 1.0);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(_headRot(e.cy));
    canvas.translate(-e.cx, -e.cy);

    final sclera = rig.parts['eye${i}_sclera']!;
    canvas.drawImageRect(
        sclera.image,
        Rect.fromLTWH(0, 0, sclera.image.width.toDouble(), sclera.image.height.toDouble()),
        Rect.fromLTWH(sclera.x, sclera.y, sclera.w, sclera.h),
        paint);

    // Pupil slides inside the eye opening.
    final inner = Path()
      ..addOval(Rect.fromCenter(
          center: Offset(e.cx, e.cy), width: e.w - 3, height: e.h - 3));
    canvas.save();
    canvas.clipPath(inner);
    final pupil = rig.parts['eye${i}_pupil']!;
    final gx = pose.gazeX * e.w * 0.17;
    final gy = pose.gazeY * e.h * 0.15;
    canvas.drawImageRect(
        pupil.image,
        Rect.fromLTWH(0, 0, pupil.image.width.toDouble(), pupil.image.height.toDouble()),
        Rect.fromLTWH(pupil.x + gx, pupil.y + gy, pupil.w, pupil.h),
        paint);
    canvas.restore();

    // Eyelid: face-coloured cap that slides down, with a lash line.
    if (blink > 0.01) {
      final face = Paint()..color = Color(rig.faceColor);
      final top = e.cy - e.h / 2 - 7;
      final cover = top + blink * (e.h + 14);
      canvas.save();
      canvas.clipPath(Path()
        ..addOval(Rect.fromCenter(
            center: Offset(e.cx, e.cy), width: e.w + 12, height: e.h + 12)));
      canvas.drawRect(Rect.fromLTRB(e.cx - e.w, top - 4, e.cx + e.w, cover), face);
      canvas.restore();
      if (blink > 0.2) {
        final lineY = math.min(cover, e.cy + e.h * 0.1);
        final lash = Paint()
          ..color = const Color(0xFF1E1234)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = e.w * 0.075;
        final path = Path()
          ..moveTo(e.cx - e.w * 0.4, lineY - e.h * 0.02)
          ..quadraticBezierTo(e.cx, lineY + e.h * 0.1, e.cx + e.w * 0.4, lineY - e.h * 0.02);
        canvas.drawPath(path, lash);
      }
    }
    canvas.restore();
  }

  void _drawSweat(Canvas canvas, Paint paint) {
    if (!rig.hasSweat || pose.sweat < 0) return;
    final pv = rig.pivots['sweat'];
    if (pv == null) return;
    final p = pose.sweat.clamp(0.0, 1.0);
    final alpha = math.sin(p * math.pi).clamp(0.0, 1.0);
    if (alpha < 0.02) return;
    final part = rig.parts['sweat']!;
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, alpha));
    _drawPart(canvas, paint, part, Offset(pv.px, pv.py), extra: Offset(0, p * 34));
    canvas.restore();
  }

  void _drawGlow(Canvas canvas) {
    if (pose.glow < 0.02) return;
    final c = field(rig.coinX, rig.coinY);
    final r = rig.coinR * 1.5;
    final paint = Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(c, r, [
        Color.fromRGBO(255, 216, 77, 0.55 * pose.glow),
        const Color.fromRGBO(255, 216, 77, 0),
      ]);
    canvas.drawCircle(c, r, paint);
  }

  @override
  bool shouldRepaint(AlkanPuppetPainter old) => old.rig != rig;
}

/// Animated, articulated Alkan. Falls back to nothing if [rig] is missing
/// (callers should use the sprite renderer in that case).
class AlkanPuppet extends StatefulWidget {
  final AlkanRigAssets rig;
  final AlkanMood mood;
  final double size;

  /// Normalised look target (-1..1) – set while the user touches nearby.
  final Offset? lookAt;

  /// false = freeze in a calm rest pose (user setting / reduced motion).
  final bool animated;

  const AlkanPuppet({
    super.key,
    required this.rig,
    required this.mood,
    this.size = 180,
    this.lookAt,
    this.animated = true,
  });

  @override
  State<AlkanPuppet> createState() => _AlkanPuppetState();
}

class _AlkanPuppetState extends State<AlkanPuppet> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final AlkanRigMotion _motion = AlkanRigMotion();
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final look = widget.lookAt;
    if (look != null) _motion.lookAt(look.dx, look.dy);
    _motion.update(dt, _reduced ? AlkanMood.idle : widget.mood);
    _frame.value++;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applyMotionPref();
  }

  @override
  void didUpdateWidget(covariant AlkanPuppet old) {
    super.didUpdateWidget(old);
    if (old.animated != widget.animated) _applyMotionPref();
  }

  void _applyMotionPref() {
    final reduce = !widget.animated || (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (reduce != _reduced) {
      _reduced = reduce;
      if (reduce) {
        // Settle into a calm rest pose and stop animating.
        for (var i = 0; i < 30; i++) {
          _motion.update(0.05, AlkanMood.idle);
        }
        _frame.value++;
        _ticker.stop();
      } else if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: AlkanPuppetPainter(rig: widget.rig, pose: _motion.pose, repaint: _frame),
      ),
    );
  }
}
