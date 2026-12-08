import 'pig_mascot.dart';
import 'package:flutter/material.dart';

import '../widgets/mascot_widget.dart';
import 'alkan_brain.dart';
import 'alkan_effects.dart';
import 'alkan_reactor.dart';
import 'alkan_settings.dart';
import 'rig/alkan_puppet.dart';
import 'rig/alkan_rig_assets.dart';
import 'rig/alkan_rig_motion.dart';
import 'v2/alkan_v2_puppet.dart';

/// Maps the older [MascotState] used by auth/onboarding screens to a mood.
AlkanMood moodForMascotState(MascotState s) => switch (s) {
      MascotState.idle => AlkanMood.idle,
      MascotState.welcome => AlkanMood.greeting,
      MascotState.happy => AlkanMood.happy,
      MascotState.thinking => AlkanMood.thinking,
      MascotState.celebrating => AlkanMood.celebrating,
      MascotState.loading => AlkanMood.loading,
      MascotState.sad => AlkanMood.sad,
      MascotState.concerned => AlkanMood.concerned,
      MascotState.hidingEyes => AlkanMood.sleepy, // eyes shut while typing a password
      MascotState.looking => AlkanMood.listening,
      MascotState.typing => AlkanMood.listening,
    };

/// Visual recipe for each [AlkanMood]: which pose, how it moves, whether the
/// eyes stay shut. Kept as data so it is easy to tune.
class AlkanLook {
  final MascotPose pose;
  final MascotMotion motion;
  final bool eyesClosed;
  final Duration motionDuration;
  const AlkanLook(this.pose, this.motion,
      {this.eyesClosed = false,
      this.motionDuration = const Duration(milliseconds: 1800)});

  static AlkanLook of(AlkanMood m) => switch (m) {
        AlkanMood.idle => const AlkanLook(MascotPose.welcome, MascotMotion.float),
        AlkanMood.greeting =>
          const AlkanLook(MascotPose.goodbye, MascotMotion.float),
        AlkanMood.happy => const AlkanLook(MascotPose.goodbye, MascotMotion.bounce,
            motionDuration: Duration(milliseconds: 650)),
        AlkanMood.excited => const AlkanLook(MascotPose.celebrate, MascotMotion.bounce,
            motionDuration: Duration(milliseconds: 600)),
        AlkanMood.thinking =>
          const AlkanLook(MascotPose.aiThinking, MascotMotion.think),
        AlkanMood.listening =>
          const AlkanLook(MascotPose.aiListening, MascotMotion.float),
        AlkanMood.responding => const AlkanLook(
            MascotPose.aiAnswering, MascotMotion.bounce,
            motionDuration: Duration(milliseconds: 900)),
        AlkanMood.celebrating => const AlkanLook(
            MascotPose.celebrate, MascotMotion.bounce,
            motionDuration: Duration(milliseconds: 700)),
        AlkanMood.concerned =>
          const AlkanLook(MascotPose.warning, MascotMotion.breathe),
        AlkanMood.budgetWarning =>
          const AlkanLook(MascotPose.warning, MascotMotion.shake),
        AlkanMood.sad => const AlkanLook(MascotPose.empty, MascotMotion.breathe,
            motionDuration: Duration(milliseconds: 2600)),
        AlkanMood.sleepy => const AlkanLook(MascotPose.welcome, MascotMotion.breathe,
            eyesClosed: true, motionDuration: Duration(milliseconds: 3200)),
        AlkanMood.error => const AlkanLook(MascotPose.error, MascotMotion.shake),
        AlkanMood.offline =>
          const AlkanLook(MascotPose.offline, MascotMotion.float),
        AlkanMood.loading =>
          const AlkanLook(MascotPose.loading, MascotMotion.breathe),
        AlkanMood.encouraging =>
          const AlkanLook(MascotPose.goodbye, MascotMotion.float),
      };

  static String describe(AlkanMood m) => switch (m) {
        AlkanMood.idle => 'Alkan is relaxing',
        AlkanMood.greeting => 'Alkan is waving hello',
        AlkanMood.happy => 'Alkan is happy',
        AlkanMood.excited => 'Alkan is excited',
        AlkanMood.thinking => 'Alkan is thinking',
        AlkanMood.listening => 'Alkan is listening',
        AlkanMood.responding => 'Alkan is answering',
        AlkanMood.celebrating => 'Alkan is celebrating',
        AlkanMood.concerned => 'Alkan looks concerned',
        AlkanMood.budgetWarning => 'Alkan is warning about the budget',
        AlkanMood.sad => 'Alkan looks a little down',
        AlkanMood.sleepy => 'Alkan is sleeping',
        AlkanMood.error => 'Alkan hit a problem',
        AlkanMood.offline => 'Alkan is offline',
        AlkanMood.loading => 'Alkan is loading',
        AlkanMood.encouraging => 'Alkan is cheering you on',
      };
}

/// The animated companion: sprite (blink / breathe / float / bounce), a
/// ground shadow, vector effects and an optional speech bubble.
///
/// By default it follows [AlkanBrain.instance]; pass [mood] to pin it
/// (splash, onboarding, empty states).
class AlkanCompanion extends StatefulWidget {
  final double size;
  final AlkanMood? mood;
  final String? message;
  final bool showBubble;
  final bool showShadow;
  final VoidCallback? onTap;
  final AlkanBrain? brain;

  const AlkanCompanion({
    super.key,
    this.size = 180,
    this.mood,
    this.message,
    this.showBubble = true,
    this.showShadow = true,
    this.onTap,
    this.brain,
  });

  @override
  State<AlkanCompanion> createState() => _AlkanCompanionState();
}

class _AlkanCompanionState extends State<AlkanCompanion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fx;
  bool _reduced = false;
  AlkanRigAssets? _rig;
  AlkanRigAssets? _rigWorried;
  Offset? _look;

  AlkanBrain get _brain => widget.brain ?? AlkanBrain.instance;

  @override
  void initState() {
    super.initState();
    _fx = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2600));
    _fx.repeat();
    AlkanSettings.load();
    AlkanSettings.animations.addListener(_onAnimPref);
    AlkanSettings.vectorStyle.addListener(_onStylePref);
    _ensureRigs();
  }

  /// The classic cut-out rigs are only decoded when Classic style is in use.
  void _ensureRigs() {
    if (AlkanSettings.vectorStyle.value) return;
    if (_rig == null) {
      AlkanRigAssets.load().then((r) {
        if (mounted && r != null) setState(() => _rig = r);
      });
    }
    if (_rigWorried == null) {
      AlkanRigAssets.load(folder: 'rig_warn').then((r) {
        if (mounted && r != null) setState(() => _rigWorried = r);
      });
    }
  }

  void _onStylePref() {
    _ensureRigs();
    if (mounted) setState(() {});
  }

  AlkanRigAssets? _puppetFor(AlkanMood m) {
    if (AlkanRigMotion.puppetMoods.contains(m)) return _rig;
    if (AlkanRigMotion.worriedMoods.contains(m)) return _rigWorried;
    return null;
  }

  void _onAnimPref() {
    if (!mounted) return;
    final on = AlkanSettings.animations.value && !_reduced;
    if (on) {
      if (!_fx.isAnimating) _fx.repeat();
    } else {
      _fx.stop();
      _fx.value = 0.35;
    }
    setState(() {});
  }

  void _onPointer(PointerEvent e, double s) {
    // Alkan's eyes (and head) follow the finger while it is near him.
    final dx = ((e.localPosition.dx - s / 2) / (s / 2)).clamp(-1.0, 1.0);
    final dy = ((e.localPosition.dy - s * 0.3) / (s * 0.5)).clamp(-1.0, 1.0);
    setState(() => _look = Offset(dx, dy));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
        !AlkanSettings.animations.value;
    if (reduce != _reduced) {
      _reduced = reduce;
      if (reduce) {
        _fx.stop();
        _fx.value = 0.35;
      } else {
        _fx.repeat();
      }
    }
  }

  @override
  void dispose() {
    AlkanSettings.animations.removeListener(_onAnimPref);
    AlkanSettings.vectorStyle.removeListener(_onStylePref);
    _fx.dispose();
    super.dispose();
  }

  void _tap() {
    _brain.fire(AlkanEvent.poked);
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _brain,
      builder: (context, _) {
        final msg = widget.message ?? (widget.mood == null ? _brain.message : null);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.showBubble && msg != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(msg, textAlign: TextAlign.center),
              ),
            PigMascot(
              mood: widget.mood ?? _brain.mood,
              size: widget.size,
              onTap: widget.onTap,
            ),
          ],
        );
      },
    );
  }

  Widget buildRig(BuildContext context) {
    return ListenableBuilder(
      listenable: _brain,
      builder: (context, _) {
        final mood = widget.mood ?? _brain.mood;
        final msg = widget.message ?? (widget.mood == null ? _brain.message : null);
        final look = AlkanLook.of(mood);
        final scheme = Theme.of(context).colorScheme;
        final s = widget.size;
        final vector = AlkanSettings.vectorStyle.value;

        final sprite = SizedBox(
          width: s,
          height: s,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              if (widget.showShadow && !vector) // the vector Alkan paints its own shadow
                Positioned(
                  bottom: 0,
                  child: Container(
                    width: s * 0.55,
                    height: s * 0.07,
                    decoration: BoxDecoration(
                      shape: BoxShape.rectangle,
                      borderRadius: BorderRadius.circular(s),
                      color: Colors.black.withValues(alpha: 0.10),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(bottom: s * 0.04),
                child: Listener(
                  onPointerDown: (e) => _onPointer(e, s),
                  onPointerMove: (e) => _onPointer(e, s),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: vector
                        ? KeyedSubtree(
                            key: const ValueKey('v2'),
                            child: AlkanV2Puppet(
                                mood: mood,
                                size: s,
                                lookAt: _look,
                                animated: AlkanSettings.animations.value),
                          )
                        : (_puppetFor(mood) != null)
                        ? KeyedSubtree(
                            key: ValueKey(AlkanRigMotion.worriedMoods.contains(mood) ? 'puppet-worried' : 'puppet'),
                            child: AlkanPuppet(
                                rig: _puppetFor(mood)!, mood: mood, size: s, lookAt: _look,
                                animated: AlkanSettings.animations.value),
                          )
                        : KeyedSubtree(
                            key: ValueKey('sprite-${look.pose.name}'),
                            child: MascotView(
                              pose: look.pose,
                              motion: look.motion,
                              duration: look.motionDuration,
                              size: s,
                              holdEyesClosed: look.eyesClosed,
                              enableLife: AlkanSettings.animations.value,
                            ),
                          ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _fx,
                      builder: (context, _) => CustomPaint(
                        painter: AlkanEffectsPainter(
                          mood: mood,
                          t: _fx.value,
                          accent: scheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        final content = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.showBubble)
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.92, end: 1).animate(a),
                      child: c,
                    ),
                  ),
                  child: (msg == null || msg.isEmpty)
                      ? const SizedBox(key: ValueKey('none'), height: 0)
                      : _Bubble(key: ValueKey(msg), text: msg, maxWidth: s * 1.5 < 220 ? 220 : s * 1.5),
                ),
              ),
            sprite,
          ],
        );

        return Semantics(
          button: widget.onTap != null,
          liveRegion: true,
          label: msg == null
              ? AlkanLook.describe(mood)
              : '${AlkanLook.describe(mood)}. $msg',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tap,
            child: ExcludeSemantics(child: content),
          ),
        );
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  final String text;
  final double maxWidth;
  const _Bubble({super.key, required this.text, required this.maxWidth});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.25)),
              ),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
            CustomPaint(
              size: const Size(16, 8),
              painter: _TailPainter(scheme.surfaceContainerHighest,
                  scheme.primary.withValues(alpha: 0.25)),
            ),
          ],
        ),
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  final Color fill;
  final Color stroke;
  _TailPainter(this.fill, this.stroke);

  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width / 2, s.height)
      ..lineTo(s.width, 0);
    canvas.drawPath(p, Paint()..color = fill);
    canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = stroke);
    canvas.drawLine(Offset(1, -0.5), Offset(s.width - 1, -0.5),
        Paint()..strokeWidth = 2..color = fill);
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.fill != fill || old.stroke != stroke;
}
