import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'alkan_reactor.dart';

/// Lightweight vector effects drawn over the character sprite (confetti,
/// sparkles, thinking dots, sound waves, Zzz, status badges). One painter,
/// driven by a single looping controller value [t] in 0..1.
class AlkanEffectsPainter extends CustomPainter {
  final AlkanMood mood;
  final double t;
  final Color accent;

  AlkanEffectsPainter({
    required this.mood,
    required this.t,
    this.accent = const Color(0xFFA78BFA),
  });

  static const _confetti = [
    Color(0xFFF5C842),
    Color(0xFFEC4899),
    Color(0xFF3B82F6),
    Color(0xFF10B981),
    Color(0xFFEF4444),
    Color(0xFFA78BFA),
  ];

  static const _gold = Color(0xFFF5C842);

  @override
  void paint(Canvas canvas, Size size) {
    switch (mood) {
      case AlkanMood.celebrating:
        _confettiRain(canvas, size);
        _sparkles(canvas, size, _gold, 6);
      case AlkanMood.excited:
        _risingCoins(canvas, size);
        _sparkles(canvas, size, _gold, 5);
      case AlkanMood.happy:
      case AlkanMood.greeting:
        _sparkles(canvas, size, accent, 4);
      case AlkanMood.encouraging:
        _risingCoins(canvas, size);
      case AlkanMood.thinking:
        _dots(canvas, size, bounce: false);
      case AlkanMood.responding:
        _dots(canvas, size, bounce: true);
      case AlkanMood.listening:
        _soundWaves(canvas, size);
      case AlkanMood.concerned:
        _badge(canvas, size, const Color(0xFFF59E0B), '!', ring: true);
      case AlkanMood.budgetWarning:
        _badge(canvas, size, const Color(0xFFEF4444), '!', ring: true);
      case AlkanMood.error:
        _badge(canvas, size, const Color(0xFFEF4444), '×', ring: false);
      case AlkanMood.offline:
        _badge(canvas, size, const Color(0xFF64748B), null,
            ring: true, icon: Icons.wifi_off_rounded);
      case AlkanMood.sleepy:
        _zzz(canvas, size);
      case AlkanMood.loading:
        _orbit(canvas, size);
      case AlkanMood.sad:
      case AlkanMood.idle:
        break;
    }
  }

  // ── helpers ──────────────────────────────────────────────────────────

  double _frac(double v) => v - v.floorToDouble();

  void _confettiRain(Canvas canvas, Size s) {
    final p = Paint();
    for (var i = 0; i < 24; i++) {
      final seed = i * 0.6180339887;
      final x = _frac(seed) * s.width;
      final fall = _frac(t * (0.7 + (i % 5) * 0.12) + seed * 3);
      final y = -s.height * 0.1 + fall * s.height * 1.1;
      final sway = math.sin((t * 2 + seed) * math.pi * 2) * s.width * 0.02;
      p.color = _confetti[i % _confetti.length]
          .withValues(alpha: (1 - fall * 0.6).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x + sway, y);
      canvas.rotate((t * 4 + seed) * math.pi * 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset.zero,
              width: s.width * 0.035,
              height: s.width * 0.07),
          const Radius.circular(1.5),
        ),
        p,
      );
      canvas.restore();
    }
  }

  void _sparkles(Canvas canvas, Size s, Color c, int n) {
    for (var i = 0; i < n; i++) {
      final seed = i * 0.7548776662;
      final cx = (0.12 + _frac(seed) * 0.76) * s.width;
      final cy = (0.06 + _frac(seed * 2.3) * 0.55) * s.height;
      final phase = _frac(t + seed);
      final k = math.sin(phase * math.pi); // 0 -> 1 -> 0
      if (k <= 0.02) continue;
      _star(canvas, Offset(cx, cy), s.width * 0.045 * k, c.withValues(alpha: k));
    }
  }

  void _star(Canvas canvas, Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _risingCoins(Canvas canvas, Size s) {
    for (var i = 0; i < 5; i++) {
      final seed = i * 0.381966;
      final prog = _frac(t * 0.8 + seed);
      final x = (0.2 + _frac(seed * 5.1) * 0.6) * s.width +
          math.sin((prog + seed) * math.pi * 2) * s.width * 0.02;
      final y = s.height * (0.55 - prog * 0.5);
      final a = math.sin(prog * math.pi).clamp(0.0, 1.0);
      final r = s.width * 0.03;
      canvas.drawCircle(Offset(x, y), r,
          Paint()..color = _gold.withValues(alpha: a));
      canvas.drawCircle(
          Offset(x, y),
          r * 0.6,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFFD4A029).withValues(alpha: a));
    }
  }

  void _dots(Canvas canvas, Size s, {required bool bounce}) {
    for (var i = 0; i < 3; i++) {
      final phase = _frac(t * 1.4 - i * 0.18);
      final k = math.sin(phase * math.pi).clamp(0.0, 1.0);
      final x = s.width * (0.70 + i * 0.075);
      final y = s.height * 0.08 - (bounce ? k * s.height * 0.025 : 0);
      canvas.drawCircle(
        Offset(x, y),
        s.width * (0.018 + 0.016 * k),
        Paint()..color = accent.withValues(alpha: 0.35 + 0.65 * k),
      );
    }
  }

  void _soundWaves(Canvas canvas, Size s) {
    final origin = Offset(s.width * 0.82, s.height * 0.28);
    for (var i = 0; i < 3; i++) {
      final prog = _frac(t * 1.2 + i / 3);
      final r = s.width * (0.04 + prog * 0.14);
      canvas.drawArc(
        Rect.fromCircle(center: origin, radius: r),
        -math.pi / 3,
        math.pi * 2 / 3,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = s.width * 0.014
          ..color = accent.withValues(alpha: (1 - prog) * 0.8),
      );
    }
  }

  void _badge(Canvas canvas, Size s, Color c, String? glyph,
      {required bool ring, IconData? icon}) {
    final center = Offset(s.width * 0.84, s.height * 0.10);
    final pulse = 1 + 0.08 * math.sin(t * math.pi * 2 * 2);
    final r = s.width * 0.075 * pulse;
    if (ring) {
      final prog = _frac(t * 1.2);
      canvas.drawCircle(
        center,
        r + prog * s.width * 0.09,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = c.withValues(alpha: (1 - prog) * 0.5),
      );
    }
    canvas.drawCircle(center, r, Paint()..color = c);
    final tp = TextPainter(textDirection: TextDirection.ltr);
    if (icon != null) {
      tp.text = TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: r * 1.4,
          color: Colors.white,
        ),
      );
    } else {
      tp.text = TextSpan(
        text: glyph,
        style: TextStyle(
          fontSize: r * 1.5,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          height: 1,
        ),
      );
    }
    tp.layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _zzz(Canvas canvas, Size s) {
    for (var i = 0; i < 3; i++) {
      final prog = _frac(t * 0.5 + i / 3);
      final x = s.width * (0.66 + prog * 0.12);
      final y = s.height * (0.24 - prog * 0.2);
      final a = math.sin(prog * math.pi).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: 'Z',
          style: TextStyle(
            fontSize: s.width * (0.07 + prog * 0.07),
            fontWeight: FontWeight.w800,
            color: accent.withValues(alpha: a),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x, y));
    }
  }

  void _orbit(Canvas canvas, Size s) {
    final c = Offset(s.width * 0.5, s.height * 0.5);
    final rx = s.width * 0.47, ry = s.height * 0.46;
    for (var i = 0; i < 4; i++) {
      final a = (t + i / 4) * math.pi * 2;
      canvas.drawCircle(
        Offset(c.dx + math.cos(a) * rx, c.dy + math.sin(a) * ry),
        s.width * (0.014 + 0.006 * i),
        Paint()..color = accent.withValues(alpha: 0.25 + 0.2 * i),
      );
    }
  }

  @override
  bool shouldRepaint(AlkanEffectsPainter old) =>
      old.t != t || old.mood != mood || old.accent != accent;
}
