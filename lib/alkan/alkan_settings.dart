import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User preferences for Alkan. Turning animations off freezes him in a calm
/// pose (no blinking, no tickers, no particle effects) to save battery.
class AlkanSettings {
  AlkanSettings._();

  static const _key = 'alkan_animations';
  static final ValueNotifier<bool> animations = ValueNotifier<bool>(true);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      animations.value = p.getBool(_key) ?? true;
    } catch (_) {}
  }

  static Future<void> setAnimations(bool on) async {
    animations.value = on;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_key, on);
    } catch (_) {}
  }
}
