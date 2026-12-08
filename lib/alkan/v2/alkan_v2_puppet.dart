import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../alkan_reactor.dart';
import '../rig/alkan_rig_motion.dart';
import 'alkan_v2_painter.dart';

/// Animated vector Alkan. Same motion engine as the classic rig (blink, gaze,
/// breathing, mood poses, look-at-finger), different artwork.
class AlkanV2Puppet extends StatefulWidget {
  final AlkanMood mood;
  final double size;
  final Offset? lookAt;
  final bool animated;

  const AlkanV2Puppet({
    super.key,
    required this.mood,
    this.size = 180,
    this.lookAt,
    this.animated = true,
  });

  @override
  State<AlkanV2Puppet> createState() => _AlkanV2PuppetState();
}

class _AlkanV2PuppetState extends State<AlkanV2Puppet> with SingleTickerProviderStateMixin {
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
  void didUpdateWidget(covariant AlkanV2Puppet old) {
    super.didUpdateWidget(old);
    if (old.animated != widget.animated) _applyMotionPref();
  }

  void _applyMotionPref() {
    final reduce = !widget.animated || (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (reduce == _reduced) return;
    _reduced = reduce;
    if (reduce) {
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

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    // The drawing leaves margin around the figure; enlarge it so Alkan fills the
    // same box as the classic sprite, with his feet on the bottom edge.
    final big = s * 1.2;
    return SizedBox(
      width: s,
      height: s,
      child: OverflowBox(
        alignment: Alignment.bottomCenter,
        minWidth: big,
        maxWidth: big,
        minHeight: big,
        maxHeight: big,
        child: Transform.translate(
          offset: Offset(0, big * 0.09),
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.square(big),
              painter: AlkanV2Painter(pose: _motion.pose, repaint: _frame),
            ),
          ),
        ),
      ),
    );
  }
}
