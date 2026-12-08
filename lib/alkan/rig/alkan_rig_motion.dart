import 'dart:math' as math;

import '../alkan_reactor.dart';

/// Joint values for the cut-out Alkan rig. All angles in radians, offsets in
/// rig-canvas pixels (the rig canvas is ~547x596).
class RigPose {
  double breath = 0; // -1..1
  double lean = 0; // head sway px
  double nod = 0; // head dip px (positive = down)
  double tilt = 0; // head tilt rad
  double gazeX = 0; // -1..1
  double gazeY = 0; // -1..1
  double blinkL = 0; // 0 open .. 1 closed
  double blinkR = 0;
  double browL = 0; // -1 low .. 1 high
  double browR = 0;
  double browTiltL = 0; // + = inner end down (angry), - = worried
  double browTiltR = 0;
  double earL = 0; // rad
  double earR = 0;
  double arm = 0; // rad, 0 = original pointing pose, negative = raised
  double mouth = 0.75; // vertical scale of the open mouth
  double glow = 0; // coin glow 0..1
  double bounce = 0; // px up
  double squash = 0; // -1..1 whole body vertical squash
  double sweat = -1; // sweat drop progress 0..1, -1 = hidden
  // Used by the vector Alkan 2 (ignored by the classic cut-out rig):
  double armL = 0; // left arm, same convention as [arm]
  double smile = 0.6; // -1 frown .. +1 big smile
  double blush = 0.35; // cheek blush 0..1

  RigPose();

  static const _fields = 23;

  List<double> toList() => [
        breath, lean, nod, tilt, gazeX, gazeY, blinkL, blinkR, browL, browR,
        browTiltL, browTiltR, earL, earR, arm, mouth, glow, bounce, squash,
        sweat, armL, smile, blush,
      ];

  void setFrom(List<double> v) {
    breath = v[0]; lean = v[1]; nod = v[2]; tilt = v[3]; gazeX = v[4];
    gazeY = v[5]; blinkL = v[6]; blinkR = v[7]; browL = v[8]; browR = v[9];
    browTiltL = v[10]; browTiltR = v[11]; earL = v[12]; earR = v[13];
    arm = v[14]; mouth = v[15]; glow = v[16]; bounce = v[17]; squash = v[18];
    sweat = v[19];
    armL = v[20];
    smile = v[21];
    blush = v[22];
  }

  RigPose copy() => RigPose()..setFrom(toList());

  static int get fieldCount => _fields;
}

/// Procedural animation for the rig: mood -> target joint values (with idle
/// behaviours like blinking, eye saccades, ear twitches, weight shifts),
/// smoothed per joint so every state change is a natural transition.
/// Pure Dart (no Flutter) so it is unit-testable.
class AlkanRigMotion {
  AlkanRigMotion({math.Random? random}) : _rng = random ?? math.Random();

  final math.Random _rng;
  final RigPose pose = RigPose();

  double _t = 0;
  AlkanMood _mood = AlkanMood.idle;
  AlkanMood? _prevMood;
  double _moodTime = 0;

  // blink state
  double _nextBlinkIn = 2.5;
  double _blinkPhase = -1; // <0 idle, else seconds into current blink
  bool _doubleBlink = false;

  // gaze state
  double _gazeTx = 0, _gazeTy = 0;
  double _nextGazeIn = 1.5;

  // ear twitch
  double _nextTwitchIn = 4;
  double _twitchPhase = -1;
  int _twitchEar = 0;

  /// Moods the puppet can express convincingly. Others (concerned, error,
  /// offline, loading, sad...) need different baked faces, so they use the
  /// per-pose sprites instead.
  static const Set<AlkanMood> puppetMoods = {
    AlkanMood.idle,
    AlkanMood.greeting,
    AlkanMood.happy,
    AlkanMood.excited,
    AlkanMood.celebrating,
    AlkanMood.thinking,
    AlkanMood.listening,
    AlkanMood.responding,
    AlkanMood.encouraging,
    AlkanMood.sleepy,
  };

  /// Moods drawn with the second (worried) rig, which has a worried face and a sweat drop.
  static const Set<AlkanMood> worriedMoods = {
    AlkanMood.concerned,
    AlkanMood.budgetWarning,
    AlkanMood.sad,
  };

  double get time => _t;

  // Optional look-at target (e.g. the user's finger). Expires on its own.
  double? _lookX, _lookY;
  double _lookUntil = 0;

  /// Makes the eyes (and slightly the head) follow a point. [x],[y] are
  /// normalised -1..1 relative to the character. Held for [hold] seconds.
  void lookAt(double x, double y, {double hold = 1.6}) {
    _lookX = x.clamp(-1.0, 1.0);
    _lookY = y.clamp(-1.0, 1.0);
    _lookUntil = _t + hold;
  }

  void update(double dt, AlkanMood mood) {
    dt = dt.clamp(0.0, 0.05);
    if (mood != _mood) {
      _prevMood = _mood;
      _mood = mood;
      _moodTime = 0;
      _nextGazeIn = 0; // re-aim eyes right away
    }
    _t += dt;
    _moodTime += dt;

    final target = _target(_mood, _t, _moodTime);
    _applyGazeAndBlink(dt, target);
    _applyTwitch(dt, target);

    // Per-joint smoothing rates (higher = snappier).
    const rates = <double>[
      6, 5, 7, 5, 16, 16, 55, 55, 9, 9,
      9, 9, 12, 12, 11, 22, 6, 14, 14, 0,
      11, 14, 6,
    ];
    final cur = pose.toList();
    final tgt = target.toList();
    for (var i = 0; i < cur.length; i++) {
      final k = 1 - math.exp(-rates[i] * dt);
      cur[i] += (tgt[i] - cur[i]) * k;
    }
    cur[19] = tgt[19]; // sweat is a looping value: never smooth it
    pose.setFrom(cur);
  }

  AlkanMood? get previousMood => _prevMood;

  // ── behaviours ───────────────────────────────────────────────────────

  void _applyGazeAndBlink(double dt, RigPose target) {
    // Gaze: mood decides where to look, otherwise wander with saccades.
    final fixed = _fixedGaze(_mood);
    if (_lookX != null && _t < _lookUntil && _mood != AlkanMood.sleepy) {
      _gazeTx = _lookX!;
      _gazeTy = _lookY!;
      target.lean += _lookX! * 4;
      target.tilt += _lookX! * 0.025;
    } else if (fixed != null) {
      _gazeTx = fixed.$1;
      _gazeTy = fixed.$2;
    } else {
      _nextGazeIn -= dt;
      if (_nextGazeIn <= 0) {
        final recentre = _rng.nextInt(3) == 0;
        _gazeTx = recentre ? 0 : (_rng.nextDouble() * 2 - 1) * 0.8;
        _gazeTy = recentre ? 0 : (_rng.nextDouble() * 2 - 1) * 0.5;
        _nextGazeIn = 1.2 + _rng.nextDouble() * 2.6;
      }
    }
    target.gazeX = _gazeTx;
    target.gazeY = _gazeTy;

    // Blink.
    if (_mood == AlkanMood.sleepy) {
      target.blinkL = 1;
      target.blinkR = 1;
      _blinkPhase = -1;
      return;
    }
    if (_blinkPhase < 0) {
      _nextBlinkIn -= dt;
      if (_nextBlinkIn <= 0) {
        _blinkPhase = 0;
        _doubleBlink = _rng.nextInt(5) == 0;
      }
    }
    if (_blinkPhase >= 0) {
      _blinkPhase += dt;
      const total = 0.20;
      final v = _blinkPhase < total / 2
          ? _blinkPhase / (total / 2)
          : 1 - (_blinkPhase - total / 2) / (total / 2);
      final c = v.clamp(0.0, 1.0);
      target.blinkL = math.max(target.blinkL, c);
      target.blinkR = math.max(target.blinkR, c);
      if (_blinkPhase >= total) {
        _blinkPhase = -1;
        _nextBlinkIn = _doubleBlink ? 0.12 : 2.2 + _rng.nextDouble() * 3.8;
        _doubleBlink = false;
      }
    }
  }

  void _applyTwitch(double dt, RigPose target) {
    if (_twitchPhase < 0) {
      _nextTwitchIn -= dt;
      if (_nextTwitchIn <= 0) {
        _twitchPhase = 0;
        _twitchEar = _rng.nextInt(2);
      }
      return;
    }
    _twitchPhase += dt;
    final k = math.sin(_twitchPhase / 0.28 * math.pi * 2) *
        (1 - _twitchPhase / 0.28).clamp(0.0, 1.0);
    if (_twitchEar == 0) {
      target.earL += 0.28 * k;
    } else {
      target.earR -= 0.28 * k;
    }
    if (_twitchPhase >= 0.28) {
      _twitchPhase = -1;
      _nextTwitchIn = 3 + _rng.nextDouble() * 6;
    }
  }

  (double, double)? _fixedGaze(AlkanMood m) => switch (m) {
        AlkanMood.thinking => (-0.75, -0.85),
        AlkanMood.listening => (0.05 + 0.1 * math.sin(_t * 0.9), 0.0),
        AlkanMood.responding => (0.1 * math.sin(_t * 1.7), -0.05),
        AlkanMood.sleepy => (0, 0.6),
        AlkanMood.greeting => (0.1, -0.05),
        AlkanMood.concerned => (-0.4 + 0.1 * math.sin(_t * 0.8), 0.45),
        AlkanMood.budgetWarning => (0.65, 0.05),
        AlkanMood.sad => (0.0, 0.75),
        AlkanMood.error => (0.0, 0.35),
        AlkanMood.offline => (-0.55 + 0.1 * math.sin(_t * 0.7), 0.3),
        AlkanMood.loading => (math.cos(_t * 3.2) * 0.7, math.sin(_t * 3.2) * 0.5),
        AlkanMood.celebrating || AlkanMood.excited => (0, -0.3),
        _ => null,
      };

  /// Mood -> desired joint values (before smoothing).
  RigPose _target(AlkanMood m, double t, double mt) {
    final p = RigPose();
    // Always-on life: breathing and a slow weight shift.
    p.breath = math.sin(t * 2 * math.pi / 3.6);
    p.lean = 3.0 * math.sin(t * 2 * math.pi / 7.3);
    p.tilt = 0.012 * math.sin(t * 2 * math.pi / 9.1);
    p.arm = 0.025 * math.sin(t * 2 * math.pi / 4.4);

    switch (m) {
      case AlkanMood.idle:
        p.mouth = 0.62;
        p.browL = 0.05 * math.sin(t * 0.7);
        p.browR = 0.05 * math.sin(t * 0.7 + 1);
      case AlkanMood.greeting:
        p.arm = -0.45 + 0.28 * math.sin(mt * 9);
        p.browL = 0.55;
        p.browR = 0.55;
        p.mouth = 1.0;
        p.lean = 8 + 3 * math.sin(t * 2);
        p.tilt = -0.04;
        p.bounce = 2.5 * math.sin(mt * 4.5).abs();
        p.earL = -0.12;
        p.earR = 0.12;
      case AlkanMood.happy:
        p.arm = -0.3 + 0.18 * math.sin(mt * 7);
        p.bounce = 5 * math.sin(mt * 5).abs();
        p.squash = 0.4 * math.cos(mt * 10);
        p.browL = 0.5;
        p.browR = 0.5;
        p.mouth = 1.05;
        p.earL = -0.18;
        p.earR = 0.18;
        p.tilt = 0.035 * math.sin(mt * 3);
        p.glow = 0.5;
      case AlkanMood.excited:
      case AlkanMood.celebrating:
        p.arm = -0.62 + 0.25 * math.sin(mt * 11);
        p.bounce = 9 * math.sin(mt * 6).abs();
        p.squash = 0.8 * math.cos(mt * 12);
        p.browL = 0.9;
        p.browR = 0.9;
        p.mouth = 1.12;
        p.earL = -0.3 + 0.12 * math.sin(mt * 14);
        p.earR = 0.3 - 0.12 * math.sin(mt * 14 + 1);
        p.tilt = 0.05 * math.sin(mt * 4);
        p.glow = 1;
      case AlkanMood.thinking:
        p.tilt = 0.07;
        p.lean = -6 + 2 * math.sin(t * 1.3);
        p.nod = 2 * math.sin(t * 1.1);
        p.browL = 0.75;
        p.browR = 0.1;
        p.browTiltR = 0.35;
        p.mouth = 0.3;
        p.arm = -0.12 + 0.04 * math.sin(t * 2);
        p.earL = 0.15;
      case AlkanMood.listening:
        p.tilt = -0.075;
        p.lean = 6;
        p.browL = 0.35;
        p.browR = 0.35;
        p.earL = -0.2;
        p.earR = 0.2;
        p.mouth = 0.4;
        p.nod = 1.5 * math.sin(t * 2.4);
      case AlkanMood.responding:
        final talk = (math.sin(t * 11.3) * 0.5 + 0.5) *
            (0.6 + 0.4 * math.sin(t * 3.1).abs());
        p.mouth = 0.3 + 0.8 * talk;
        p.nod = 2.5 * math.sin(t * 5.2);
        p.arm = -0.32 + 0.24 * math.sin(t * 3.2);
        p.browL = 0.3 + 0.25 * math.sin(t * 5.2);
        p.browR = 0.3 + 0.25 * math.sin(t * 5.2 + 0.6);
        p.lean = 4 * math.sin(t * 1.9);
        p.glow = 0.3;
      case AlkanMood.encouraging:
        p.arm = -0.25 + 0.16 * math.sin(mt * 4);
        p.browL = 0.4;
        p.browR = 0.4;
        p.mouth = 0.92;
        p.lean = 5;
        p.glow = 0.6;
        p.bounce = 2 * math.sin(mt * 3.5).abs();
      case AlkanMood.sleepy:
        p.breath = math.sin(t * 2 * math.pi / 5.2) * 1.2;
        p.nod = 6 * (0.5 + 0.5 * math.sin(t * 0.9));
        p.tilt = 0.045;
        p.mouth = 0.22;
        p.earL = 0.35;
        p.earR = -0.35;
        p.browL = -0.3;
        p.browR = -0.3;
        p.lean = 0;
      case AlkanMood.concerned:
        p.browL = 0.55;
        p.browR = 0.55;
        p.browTiltL = -0.8; // inner ends up = worried
        p.browTiltR = -0.8;
        p.mouth = 0.55 + 0.05 * math.sin(t * 9);
        p.earL = 0.2;
        p.earR = -0.2;
        p.lean = -3 + 2 * math.sin(t * 1.1);
        p.tilt = -0.03;
        p.nod = 2 + 1.5 * math.sin(t * 1.6);
        p.arm = -0.04 + 0.03 * math.sin(t * 2);
        p.sweat = (t * 0.35) % 1;
      case AlkanMood.budgetWarning:
        p.browL = 0.9;
        p.browR = 0.9;
        p.browTiltL = -1.0;
        p.browTiltR = -1.0;
        p.mouth = 0.9;
        p.lean = 14 * math.sin(mt * 12) * math.max(0.0, 1 - mt / 1.6);
        p.arm = -0.14 + 0.1 * math.sin(t * 6);
        p.earL = 0.1;
        p.earR = -0.1;
        p.nod = 1.5;
        p.sweat = (t * 0.7) % 1;
      case AlkanMood.sad:
        p.browL = -0.15;
        p.browR = -0.15;
        p.browTiltL = -0.9;
        p.browTiltR = -0.9;
        p.mouth = 0.3;
        p.earL = 0.35;
        p.earR = -0.35;
        p.nod = 5 + 1.5 * math.sin(t * 1.2);
        p.arm = 0.1;
        p.breath = math.sin(t * 2 * math.pi / 4.6) * 1.1;
      // Not puppet moods; keep a calm neutral so a stray call looks sane.
      case AlkanMood.error:
      case AlkanMood.offline:
      case AlkanMood.loading:
        p.mouth = 0.4;
        p.browL = -0.2;
        p.browR = -0.2;
    }
    _applyFace(m, p, mt);
    return p;
  }

  /// Face + left-arm values used by the vector Alkan 2 (the classic rig ignores them).
  void _applyFace(AlkanMood m, RigPose p, double mt) {
    switch (m) {
      case AlkanMood.idle:
        p.smile = 0.55;
      case AlkanMood.greeting:
        p.smile = 1;
        p.armL = 0.04 * math.sin(mt * 4);
      case AlkanMood.happy:
        p.smile = 1;
        p.armL = -0.3 + 0.18 * math.sin(mt * 7 + 1);
        p.blush = 0.5;
      case AlkanMood.excited:
      case AlkanMood.celebrating:
        p.smile = 1;
        p.armL = p.arm; // both arms up
        p.blush = 0.6;
      case AlkanMood.thinking:
        p.smile = 0.1;
        p.armL = -0.1;
      case AlkanMood.listening:
        p.smile = 0.4;
      case AlkanMood.responding:
        p.smile = 0.6;
        p.armL = 0.05 * math.sin(_t * 3);
      case AlkanMood.encouraging:
        p.smile = 0.9;
        p.armL = p.arm * 0.6;
        p.blush = 0.5;
      case AlkanMood.sleepy:
        p.smile = 0.3;
        p.blush = 0.55;
      case AlkanMood.concerned:
        p.smile = -0.85;
        p.mouth = 0.3;
      case AlkanMood.budgetWarning:
        p.smile = -0.7;
        p.armL = -0.1 + 0.08 * math.sin(_t * 7);
      case AlkanMood.sad:
        p.smile = -0.9;
        p.mouth = 0.3;
        p.blush = 0.25;
      case AlkanMood.error:
        p.smile = -0.7;
        p.mouth = 0.45;
        p.browL = 0.5;
        p.browR = 0.5;
        p.browTiltL = -0.9;
        p.browTiltR = -0.9;
        p.lean = 12 * math.sin(mt * 13) * math.max(0.0, 1 - mt / 1.2);
        p.sweat = (_t * 0.6) % 1;
      case AlkanMood.offline:
        p.smile = -0.2;
        p.mouth = 0.3;
        p.browL = 0.2;
        p.browR = 0.2;
        p.browTiltL = -0.5;
        p.browTiltR = -0.5;
        p.blush = 0.2;
      case AlkanMood.loading:
        p.smile = 0.3;
        p.mouth = 0.3;
        p.tilt = 0.03 * math.sin(_t * 1.6);
    }
  }
}
