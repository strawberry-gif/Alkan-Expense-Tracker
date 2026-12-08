/// Plain value types used by the local finance engine.
///
/// The engine is intentionally free of Flutter and database imports so every
/// calculation can be unit-tested and reused by the AI layer.
library;

enum TxnKind { income, expense, transfer }

/// One money movement. Transfers between the user's own accounts are
/// [TxnKind.transfer] and are never counted as income or expense.
class FinanceTxn {
  final String id;
  final TxnKind kind;
  final double amount; // always positive
  final DateTime date;
  final String category; // expense category or income source
  final String? merchant;
  final String? note;

  const FinanceTxn({
    required this.id,
    required this.kind,
    required this.amount,
    required this.date,
    this.category = 'Other',
    this.merchant,
    this.note,
  });
}

class PeriodSummary {
  final double income;
  final double expense;
  final int incomeCount;
  final int expenseCount;

  const PeriodSummary({
    required this.income,
    required this.expense,
    required this.incomeCount,
    required this.expenseCount,
  });

  double get net => income - expense;

  /// Share of income kept, or null when there was no income.
  double? get savingsRate => income > 0 ? net / income : null;
}

class CategoryTotal {
  final String category;
  final double total;
  final double share; // 0..1 of total expenses
  final int count;

  const CategoryTotal(this.category, this.total, this.share, this.count);
}

enum BudgetOutlook { noBudget, onTrack, watch, likelyOver, over }

enum ForecastConfidence { low, medium, high }

class MonthForecast {
  final double spentSoFar;
  final double dailyRate;
  final double projectedSpend;
  final int daysElapsed;
  final int daysRemaining;
  final double? budget;
  final BudgetOutlook outlook;
  final ForecastConfidence confidence;

  const MonthForecast({
    required this.spentSoFar,
    required this.dailyRate,
    required this.projectedSpend,
    required this.daysElapsed,
    required this.daysRemaining,
    required this.budget,
    required this.outlook,
    required this.confidence,
  });

  double? get projectedBudgetLeft =>
      budget == null ? null : budget! - projectedSpend;

  /// Forecasts are estimates; UI and AI text must say so.
  static const String disclaimer = 'Estimate based on your spending so far.';
}

enum AnomalyKind { largeTransaction, categorySpike }

class Anomaly {
  final AnomalyKind kind;
  final String category;
  final double amount;
  final String? txnId;
  final String reason;

  const Anomaly({
    required this.kind,
    required this.category,
    required this.amount,
    required this.reason,
    this.txnId,
  });
}

class RecurringCandidate {
  final String label;
  final double typicalAmount;
  final int occurrences;
  final int averageGapDays;
  final DateTime lastSeen;
  final DateTime nextExpected;

  const RecurringCandidate({
    required this.label,
    required this.typicalAmount,
    required this.occurrences,
    required this.averageGapDays,
    required this.lastSeen,
    required this.nextExpected,
  });
}

enum AffordVerdict { yes, tight, no, unknown }

class Affordability {
  final AffordVerdict verdict;
  final double? safeToSpend;
  final String explanation;

  const Affordability(this.verdict, this.safeToSpend, this.explanation);
}

/// Emotional read of the user's finances. UI maps this to a mascot state;
/// kept here so the logic stays testable and shame-free.
enum FinanceMood { calm, encouraged, watchful, concerned }
