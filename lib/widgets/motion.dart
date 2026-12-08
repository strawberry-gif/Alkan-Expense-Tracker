import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

class PressSpring extends StatefulWidget {
  final Widget child;
  final bool enabled;
  const PressSpring({super.key, required this.child, this.enabled = true});

  @override
  State<PressSpring> createState() => _PressSpringState();
}

class _PressSpringState extends State<PressSpring>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController.unbounded(vsync: this, value: 1);

  void _to(double target) {
    if (!widget.enabled || MediaQuery.of(context).disableAnimations) {
      _c.value = 1;
      return;
    }
    const spring = SpringDescription(mass: 1, stiffness: 520, damping: 24);
    _c.animateWith(SpringSimulation(spring, _c.value, target, _c.velocity));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _to(0.96),
        onPointerUp: (_) => _to(1),
        onPointerCancel: (_) => _to(1),
        child: ScaleTransition(scale: _c, child: widget.child),
      );
}

class AlkanPageTransitions extends PageTransitionsBuilder {
  const AlkanPageTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
      Animation<double> animation, Animation<double> secondary, Widget child) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final curve = CurveTween(curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: animation.drive(curve),
      child: SlideTransition(
        position: animation.drive(
            Tween(begin: const Offset(0.06, 0), end: Offset.zero).chain(curve)),
        child: child,
      ),
    );
  }
}

class TabFade extends StatefulWidget {
  final int index;
  final Widget child;
  const TabFade({super.key, required this.index, required this.child});

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 240), value: 1);

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index &&
        !MediaQuery.of(context).disableAnimations) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: CurvedAnimation(parent: _c, curve: Curves.easeOut),
        child: widget.child,
      );
}
