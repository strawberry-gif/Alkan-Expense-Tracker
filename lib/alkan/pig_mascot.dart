import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'alkan_reactor.dart';

class PigMascot extends StatefulWidget {
  final AlkanMood mood;
  final double size;
  final VoidCallback? onTap;
  const PigMascot({super.key, required this.mood, required this.size, this.onTap});

  @override
  State<PigMascot> createState() => _PigMascotState();
}

class _PigMascotState extends State<PigMascot> with TickerProviderStateMixin {
  late final AnimationController _idle = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2800));
  late final AnimationController _hop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 650));
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.of(context).disableAnimations;
    if (_reduce) {
      _idle.stop();
      _hop.value = 0;
    } else if (!_idle.isAnimating) {
      _idle.repeat();
      _hop.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(PigMascot old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood && !_reduce) _hop.forward(from: 0);
  }

  @override
  void dispose() {
    _idle.dispose();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          if (!_reduce) _hop.forward(from: 0);
          widget.onTap?.call();
        },
        child: AnimatedBuilder(
          animation: Listenable.merge([_idle, _hop]),
          child: Image.asset('assets/mascot/alkan_3d.png',
              height: widget.size, semanticLabel: 'Alkan'),
          builder: (_, child) {
            final t = _idle.value * 2 * math.pi;
            final h = _hop.value;
            final jump = math.sin(h * math.pi);
            final size = widget.size;
            var dx = 0.0, dy = 0.0, angle = math.sin(t) * 0.012;
            var breathe = math.sin(t) * 0.014;
            switch (widget.mood) {
              case AlkanMood.greeting:
                angle = math.sin(t * 3) * 0.06;
              case AlkanMood.happy || AlkanMood.encouraging:
                dy = -math.sin(t * 2).abs() * size * 0.025;
              case AlkanMood.excited || AlkanMood.celebrating:
                dy = -math.sin(t * 3).abs() * size * 0.08;
                angle = math.sin(t * 3) * 0.05;
              case AlkanMood.thinking || AlkanMood.loading:
                angle = math.sin(t) * 0.08;
              case AlkanMood.listening:
                angle = 0.07;
              case AlkanMood.responding:
                breathe = math.sin(t * 5) * 0.022;
              case AlkanMood.concerned || AlkanMood.budgetWarning || AlkanMood.error:
                dx = math.sin(t * 8) * size * 0.012;
              case AlkanMood.sad || AlkanMood.offline:
                angle = -0.05;
                dy = size * 0.015;
              case AlkanMood.sleepy:
                angle = 0.09 + math.sin(t) * 0.02;
                breathe = math.sin(t) * 0.025;
              case AlkanMood.idle:
                break;
            }
            final squash = math.sin(h * math.pi * 3) * (1 - h) * 0.09;
            return Transform.translate(
              offset: Offset(dx, dy - jump * size * 0.12),
              child: Transform.rotate(
                angle: angle,
                alignment: Alignment.bottomCenter,
                child: Transform.scale(
                  scaleX: 1 - breathe * 0.4 + squash,
                  scaleY: 1 + breathe - squash,
                  alignment: Alignment.bottomCenter,
                  child: child,
                ),
              ),
            );
          },
        ),
      );
}
