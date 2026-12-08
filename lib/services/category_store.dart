import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../finance/category_rules.dart';
import '../utils/constants.dart';

/// Built-in categories plus the user's own. Custom names live in local
/// preferences; transactions only store the category *name*, so deleting a
/// custom category never changes or removes existing transactions.
class CategoryStore {
  CategoryStore._();

  static const _kExpense = 'custom_expense_categories';
  static const _kIncome = 'custom_income_categories';

  static List<String> _expense = const [];
  static List<String> _income = const [];
  static bool _loaded = false;

  /// Bumps whenever the lists change.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static List<String> get expense => [...AppConstants.defaultCategories, ..._expense];
  static List<String> get income => [...AppConstants.incomeSources, ..._income];
  static List<String> get customExpense => _expense;
  static List<String> get customIncome => _income;

  static Future<void> load() async {
    if (_loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      _expense = p.getStringList(_kExpense) ?? const [];
      _income = p.getStringList(_kIncome) ?? const [];
      _loaded = true;
      changes.value++;
    } catch (_) {}
  }

  /// Returns an error message, or null on success.
  static Future<String?> add({required bool income, required String name}) async {
    await load();
    final existing = income ? CategoryStore.income : expense;
    final err = CategoryRules.validate(name, existing);
    if (err != null) return err;
    final clean = CategoryRules.normalize(name);
    final list = [...(income ? _income : _expense), clean];
    await _save(income, list);
    return null;
  }

  static Future<void> remove({required bool income, required String name}) async {
    await load();
    final list = [...(income ? _income : _expense)]..remove(name);
    await _save(income, list);
  }

  static Future<void> _save(bool income, List<String> list) async {
    if (income) {
      _income = list;
    } else {
      _expense = list;
    }
    changes.value++;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(income ? _kIncome : _kExpense, list);
    } catch (_) {}
  }
}
