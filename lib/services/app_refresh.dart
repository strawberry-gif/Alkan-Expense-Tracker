import 'package:flutter/foundation.dart';

/// Lightweight "data may have changed" signal. The tab shell bumps it when
/// the user returns to a tab that stays mounted (IndexedStack), so Home
/// never shows stale totals after adding something on another tab.
class AppRefresh extends ChangeNotifier {
  AppRefresh._();
  static final AppRefresh instance = AppRefresh._();

  void bump() => notifyListeners();
}
