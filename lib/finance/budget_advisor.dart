import 'finance_engine.dart';
import 'finance_models.dart';

enum BudgetTipKind { create, raise, lower }

class BudgetTip {
  final BudgetTipKind kind;
  final String category;
  final double? currentLimit;
  final double suggestedLimit;
  final String reason;
  const BudgetTip(this.kind, this.category, this.currentLimit, this.suggestedLimit, this.reason);
}

class MonthTotal {
  final int year;
  final int month;
  final double expense;
  final double income;
  const MonthTotal(this.year, this.month, this.expense, this.income);
}

/// Explainable budget suggestions from the user's own history. A category
/// needs at least two earlier months of spending before any advice is given.
class BudgetAdvisor {
  BudgetAdvisor._();

  static double _roundUp(double v, double step) => (v / step).ceilToDouble() * step;

  static String _p(double v) =>
      '₱${v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',')}';

  /// [categoryLimits] maps category -> current monthly limit (only categories
  /// that already have a budget).
  static List<BudgetTip> advise(
    List<FinanceTxn> txns,
    Map<String, double> categoryLimits, {
    required DateTime now,
    int monthsBack = 3,
  }) {
    final perCat = <String, List<double>>{};
    for (var i = 1; i <= monthsBack; i++) {
      final m = DateTime(now.year, now.month - i);
      final cats = FinanceEngine.categoryBreakdown(txns,
          from: m, toExclusive: DateTime(m.year, m.month + 1));
      for (final c in cats) {
        (perCat[c.category] ??= []).add(c.total);
      }
    }
    final tips = <BudgetTip>[];
    perCat.forEach((cat, months) {
      if (months.length < 2) return;
      final avg = months.reduce((a, b) => a + b) / months.length;
      final limit = categoryLimits[cat];
      if (limit == null) {
        if (avg < 100) return;
        final s = _roundUp(avg * 1.05, 50);
        tips.add(BudgetTip(BudgetTipKind.create, cat, null, s,
            'You usually spend about ${_p(avg)} a month on $cat (last ${months.length} months). A limit of ${_p(s)} would fit.'));
        return;
      }
      final over = months.where((m) => m > limit).length;
      if (over >= 2) {
        final s = _roundUp(avg * 1.05, 50);
        tips.add(BudgetTip(BudgetTipKind.raise, cat, limit, s,
            'You went over ${_p(limit)} in $over of the last ${months.length} months (average ${_p(avg)}). Consider ${_p(s)}, or trim $cat.'));
      } else if (avg <= limit * 0.6) {
        final s = _roundUp(avg * 1.15, 50);
        if (s < limit) {
          tips.add(BudgetTip(BudgetTipKind.lower, cat, limit, s,
              'You typically use ${_p(avg)} of ${_p(limit)} (${(avg / limit * 100).round()}%). A ${_p(s)} limit still leaves room and frees up ${_p(limit - s)}.'));
        }
      }
    });
    tips.sort((a, b) => a.category.compareTo(b.category));
    return tips;
  }

  /// Oldest -> newest, including the current (partial) month.
  static List<MonthTotal> history(List<FinanceTxn> txns, DateTime now, {int months = 6}) {
    final out = <MonthTotal>[];
    for (var i = months - 1; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i);
      final s = FinanceEngine.summarizeMonth(txns, m.year, m.month);
      out.add(MonthTotal(m.year, m.month, s.expense, s.income));
    }
    return out;
  }
}
