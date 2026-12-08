import '../alerts/alert_rules.dart';
import '../finance/finance_engine.dart';
import '../finance/finance_models.dart';
import '../services/app_data_service.dart';
import 'alkan_brain.dart';
import 'alkan_reactor.dart';

/// Connects real app events to Alkan. Every method is failure-safe: a
/// problem here must never break saving a transaction.
class AlkanTriggers {
  AlkanTriggers._();

  static final AlkanBrain _brain = AlkanBrain.instance;

  /// Ambient mood that follows the user's actual finances.
  static AlkanMood ambientFor(AppData d) {
    final mood = FinanceEngine.moodFor(d.forecast, savingsRate: d.month.savingsRate);
    return switch (mood) {
      FinanceMood.concerned => AlkanMood.concerned,
      FinanceMood.watchful => AlkanMood.concerned,
      FinanceMood.encouraged => AlkanMood.idle,
      FinanceMood.calm => AlkanMood.idle,
    };
  }

  static Future<void> refreshAmbient([AppData? data]) async {
    try {
      final d = data ?? await AppDataService.load();
      _brain.setAmbient(ambientFor(d));
    } catch (_) {}
  }

  static Future<void> afterExpenseSaved({required String category}) async {
    try {
      final d = await AppDataService.load();
      BudgetStatus? worst;
      for (final b in d.budgetStatuses) {
        if (b.limit <= 0) continue;
        if (b.category != null && b.category != category) continue;
        if (worst == null || b.spent / b.limit > worst.spent / worst.limit) worst = b;
      }
      if (worst != null && worst.spent > worst.limit) {
        final name = worst.category ?? 'Overall';
        _brain.fire(AlkanEvent.budgetExceeded,
            detail: '$name is over budget. Let\'s see what we can adjust.');
      } else if (worst != null && worst.spent / worst.limit >= 0.8) {
        final name = worst.category ?? 'Your';
        _brain.fire(AlkanEvent.budgetNear,
            detail: '$name budget is ${(worst.spent / worst.limit * 100).round()}% used.');
      } else {
        _brain.fire(AlkanEvent.expenseAdded);
      }
      _brain.setAmbient(ambientFor(d));
    } catch (_) {
      _brain.fire(AlkanEvent.expenseAdded);
    }
  }

  static void incomeSaved() => _brain.fire(AlkanEvent.incomeAdded);

  static void goalContributed({required double saved, required double target, required bool reached, required String name}) {
    if (reached) {
      _brain.fire(AlkanEvent.goalReached, detail: '$name reached! You did it!');
    } else {
      final pct = target <= 0 ? 0 : (saved / target * 100).round();
      _brain.fire(AlkanEvent.goalProgress, detail: '$name is $pct% there. Keep going!');
    }
  }

  static void problem([String? message]) =>
      _brain.fire(AlkanEvent.errorOccurred, detail: message);
}
