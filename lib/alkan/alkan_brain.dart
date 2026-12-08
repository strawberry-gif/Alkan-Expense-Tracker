import 'dart:async';

import 'package:flutter/foundation.dart';

import 'alkan_reactor.dart';

/// App-wide controller for Alkan. Screens call [fire] when real things
/// happen (expense saved, budget exceeded, goal reached...) and every
/// visible [AlkanCompanion] reacts. Cooldowns/priorities live in
/// [AlkanReactor], so callers never need to rate-limit themselves.
class AlkanBrain extends ChangeNotifier {
  AlkanBrain._() : _reactor = AlkanReactor();

  @visibleForTesting
  AlkanBrain.forTest(AlkanReactor reactor) : _reactor = reactor;

  static final AlkanBrain instance = AlkanBrain._();

  final AlkanReactor _reactor;
  Timer? _revert;
  Timer? _sleep;

  AlkanMood _mood = AlkanMood.idle;
  AlkanMood _ambient = AlkanMood.idle;
  String? _message;
  int _pulse = 0;

  /// What Alkan is doing right now.
  AlkanMood get mood => _mood;

  /// Optional speech-bubble text for the current reaction.
  String? get message => _message;

  /// Increments on every accepted reaction so one-shot effects can replay.
  int get pulse => _pulse;

  static const Duration _sleepAfter = Duration(seconds: 90);

  /// Report a real app event.
  void fire(AlkanEvent event, {String? detail}) {
    final r = _reactor.react(event, detail: detail);
    if (r == null) {
      _wake();
      return;
    }
    _revert?.cancel();
    _mood = r.mood;
    _message = r.message;
    _pulse++;
    notifyListeners();
    _revert = Timer(r.hold, _settle);
    _armSleep();
  }

  /// Longer-lived background state (e.g. concerned while over budget).
  /// Reactions play on top of it and then return to it.
  void setAmbient(AlkanMood mood) {
    if (_ambient == mood) return;
    _ambient = mood;
    if (_revert == null || !_revert!.isActive) {
      _mood = mood;
      _message = null;
      notifyListeners();
    }
    _armSleep();
  }

  /// Call on any user interaction so Alkan doesn't doze off mid-use.
  void touch() => _wake();

  void _settle() {
    _reactor.clearActive();
    _mood = _ambient;
    _message = null;
    notifyListeners();
    _armSleep();
  }

  void _wake() {
    if (_mood == AlkanMood.sleepy) {
      _mood = _ambient;
      _message = null;
      notifyListeners();
    }
    _armSleep();
  }

  void _armSleep() {
    _sleep?.cancel();
    _sleep = Timer(_sleepAfter, () {
      if (_ambient == AlkanMood.idle &&
          (_revert == null || !_revert!.isActive)) {
        _mood = AlkanMood.sleepy;
        _message = null;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _revert?.cancel();
    _sleep?.cancel();
    super.dispose();
  }
}
