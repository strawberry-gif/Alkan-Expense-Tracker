import 'dart:math' as math;

import 'finance_models.dart';

/// Deterministic, explainable finance calculations. No LLM is involved:
/// the AI layer should call these and only *phrase* the results.
class FinanceEngine {
  FinanceEngine._();

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static int daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  static double round2(double v) => (v * 100).roundToDouble() / 100;

  // ── Summaries ───────────────────────────────────────────────────────────

  /// Summary for [from] (inclusive) to [toExclusive]. Transfers are ignored.
  static PeriodSummary summarize(
    Iterable<FinanceTxn> txns, {
    required DateTime from,
    required DateTime toExclusive,
  }) {
    double inc = 0, exp = 0;
    int ic = 0, ec = 0;
    for (final t in txns) {
      if (t.kind == TxnKind.transfer) continue;
      if (t.date.isBefore(from) || !t.date.isBefore(toExclusive)) continue;
      if (t.kind == TxnKind.income) {
        inc += t.amount;
        ic++;
      } else {
        exp += t.amount;
        ec++;
      }
    }
    return PeriodSummary(
      income: round2(inc),
      expense: round2(exp),
      incomeCount: ic,
      expenseCount: ec,
    );
  }

  static PeriodSummary summarizeMonth(
          Iterable<FinanceTxn> txns, int year, int month) =>
      summarize(txns,
          from: DateTime(year, month), toExclusive: DateTime(year, month + 1));

  /// Expense totals per category, largest first.
  static List<CategoryTotal> categoryBreakdown(
    Iterable<FinanceTxn> txns, {
    required DateTime from,
    required DateTime toExclusive,
  }) {
    final totals = <String, double>{};
    final counts = <String, int>{};
    double all = 0;
    for (final t in txns) {
      if (t.kind != TxnKind.expense) continue;
      if (t.date.isBefore(from) || !t.date.isBefore(toExclusive)) continue;
      totals[t.category] = (totals[t.category] ?? 0) + t.amount;
      counts[t.category] = (counts[t.category] ?? 0) + 1;
      all += t.amount;
    }
    final out = totals.entries
        .map((e) => CategoryTotal(
            e.key, round2(e.value), all > 0 ? e.value / all : 0, counts[e.key]!))
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    return out;
  }

  /// Net balance of an account from an opening balance. Transfers move money
  /// between accounts: pass [transferIn]/[transferOut] for this account only.
  static double accountBalance({
    required double opening,
    required double income,
    required double expense,
    double transferIn = 0,
    double transferOut = 0,
  }) =>
      round2(opening + income - expense + transferIn - transferOut);

  // ── Forecast ────────────────────────────────────────────────────────────

  /// End-of-month projection.
  ///
  /// daily rate = month-to-date spend / days elapsed. In the first week the
  /// sample is thin, so it is blended with the trailing 30-day rate (when
  /// there is history) to avoid wild swings.
  static MonthForecast forecastMonth(
    Iterable<FinanceTxn> txns, {
    required DateTime now,
    double? budget,
  }) {
    final today = _day(now);
    final monthStart = DateTime(today.year, today.month);
    final dim = daysInMonth(today.year, today.month);
    final elapsed = today.day;
    final remaining = dim - elapsed;

    final spent = summarize(txns,
            from: monthStart, toExclusive: today.add(const Duration(days: 1)))
        .expense;
    final mtdRate = spent / elapsed;

    var rate = mtdRate;
    final trailFrom = today.subtract(const Duration(days: 30));
    final trailing = summarize(txns,
            from: trailFrom, toExclusive: today.add(const Duration(days: 1)))
        .expense;
    final hasHistory = txns.any((t) =>
        t.kind == TxnKind.expense && t.date.isBefore(monthStart));
    if (elapsed < 7 && hasHistory) {
      final w = elapsed / 7; // weight on this month's own data
      rate = mtdRate * w + (trailing / 30) * (1 - w);
    }

    final projected = round2(spent + rate * remaining);
    final conf = elapsed >= 15
        ? ForecastConfidence.high
        : (elapsed >= 7 || hasHistory)
            ? ForecastConfidence.medium
            : ForecastConfidence.low;

    return MonthForecast(
      spentSoFar: spent,
      dailyRate: round2(rate),
      projectedSpend: projected,
      daysElapsed: elapsed,
      daysRemaining: remaining,
      budget: budget,
      outlook: _outlook(spent, projected, budget),
      confidence: conf,
    );
  }

  static BudgetOutlook _outlook(double spent, double projected, double? b) {
    if (b == null || b <= 0) return BudgetOutlook.noBudget;
    if (spent > b) return BudgetOutlook.over;
    if (projected > b) return BudgetOutlook.likelyOver;
    if (spent >= b * 0.8 || projected >= b * 0.9) return BudgetOutlook.watch;
    return BudgetOutlook.onTrack;
  }

  static FinanceMood moodFor(MonthForecast f, {double? savingsRate}) {
    switch (f.outlook) {
      case BudgetOutlook.over:
      case BudgetOutlook.likelyOver:
        return FinanceMood.concerned;
      case BudgetOutlook.watch:
        return FinanceMood.watchful;
      case BudgetOutlook.onTrack:
        return FinanceMood.encouraged;
      case BudgetOutlook.noBudget:
        return (savingsRate != null && savingsRate >= 0.2)
            ? FinanceMood.encouraged
            : FinanceMood.calm;
    }
  }

  static Affordability canAfford(
    double price,
    MonthForecast f, {
    double? availableBalance,
  }) {
    double? safe;
    String basis;
    if (f.budget != null && f.budget! > 0) {
      safe = f.budget! - f.projectedSpend;
      basis = 'your monthly budget minus projected spending';
    } else if (availableBalance != null) {
      safe = availableBalance - (f.projectedSpend - f.spentSoFar);
      basis = 'your balance minus the spending still expected this month';
    } else {
      return const Affordability(AffordVerdict.unknown, null,
          'Set a monthly budget or add income so I can judge this.');
    }
    safe = round2(safe);
    if (price <= safe * 0.7) {
      return Affordability(AffordVerdict.yes, safe,
          'About ${safe.toStringAsFixed(2)} looks free ($basis). This fits comfortably. ${MonthForecast.disclaimer}');
    }
    if (price <= safe) {
      return Affordability(AffordVerdict.tight, safe,
          'About ${safe.toStringAsFixed(2)} looks free ($basis), so it fits but leaves little room. ${MonthForecast.disclaimer}');
    }
    return Affordability(AffordVerdict.no, math.max(0, safe),
        'Only about ${math.max(0, safe).toStringAsFixed(2)} looks free ($basis), which is less than the price. ${MonthForecast.disclaimer}');
  }

  // ── Anomalies ───────────────────────────────────────────────────────────

  /// Flags expenses that are unusual *for that category*, using the median and
  /// MAD (robust to outliers). Needs [minHistory] prior expenses in the
  /// category; otherwise nothing is flagged rather than guessing.
  static List<Anomaly> detectLargeTransactions(
    Iterable<FinanceTxn> txns, {
    required DateTime since,
    int minHistory = 8,
    double threshold = 3.5,
  }) {
    final byCat = <String, List<FinanceTxn>>{};
    for (final t in txns) {
      if (t.kind == TxnKind.expense) {
        (byCat[t.category] ??= []).add(t);
      }
    }
    final out = <Anomaly>[];
    byCat.forEach((cat, list) {
      list.sort((a, b) => a.date.compareTo(b.date));
      for (final t in list) {
        if (t.date.isBefore(since)) continue;
        final history = list
            .where((o) => o.date.isBefore(t.date) && o.id != t.id)
            .map((o) => o.amount)
            .toList();
        if (history.length < minHistory) continue;
        final med = _median(history);
        final mad = _median(history.map((v) => (v - med).abs()).toList());
        // Floor the spread so near-identical history doesn't flag everything.
        final spread = math.max(1.4826 * mad, med * 0.15);
        if (spread <= 0) continue;
        final z = (t.amount - med) / spread;
        if (z >= threshold && t.amount >= med * 1.5) {
          out.add(Anomaly(
            kind: AnomalyKind.largeTransaction,
            category: cat,
            amount: t.amount,
            txnId: t.id,
            reason:
                '${t.amount.toStringAsFixed(2)} is about ${(t.amount / med).toStringAsFixed(1)}x your usual $cat expense (typically ${med.toStringAsFixed(2)}).',
          ));
        }
      }
    });
    return out;
  }

  /// Category spend this month vs the average of up to 3 prior full months.
  /// Needs >= 2 prior months with spending in that category.
  static List<Anomaly> detectCategorySpikes(
    Iterable<FinanceTxn> txns, {
    required DateTime now,
    double ratio = 1.5,
    double minIncrease = 500,
  }) {
    final cur = categoryBreakdown(txns,
        from: DateTime(now.year, now.month),
        toExclusive: DateTime(now.year, now.month + 1));
    final prior = <Map<String, double>>[];
    for (var i = 1; i <= 3; i++) {
      final m = DateTime(now.year, now.month - i);
      final b = categoryBreakdown(txns,
          from: m, toExclusive: DateTime(m.year, m.month + 1));
      prior.add({for (final c in b) c.category: c.total});
    }
    final out = <Anomaly>[];
    // Pace-adjust: compare against the same share of the month elapsed, so a
    // spike is not reported just because the month is complete and prior ones are.
    final dim = daysInMonth(now.year, now.month);
    final paceFactor = dim / math.max(1, now.day);
    for (final c in cur) {
      final past = prior
          .map((m) => m[c.category])
          .whereType<double>()
          .toList();
      if (past.length < 2) continue;
      final avg = past.reduce((a, b) => a + b) / past.length;
      final pace = c.total * paceFactor;
      if (now.day >= 10 && pace >= avg * ratio && c.total - avg * (now.day / dim) >= minIncrease) {
        out.add(Anomaly(
          kind: AnomalyKind.categorySpike,
          category: c.category,
          amount: c.total,
          reason:
              '${c.category} is at ${c.total.toStringAsFixed(2)} so far, on pace for about ${pace.toStringAsFixed(0)} versus a usual ${avg.toStringAsFixed(0)}.',
        ));
      }
    }
    return out;
  }

  // ── Recurring ───────────────────────────────────────────────────────────

  /// Finds likely monthly/weekly repeating expenses: >= [minOccurrences]
  /// entries with the same merchant (or category+note) and similar amounts
  /// at regular intervals. These are *suggestions* for the user to confirm.
  static List<RecurringCandidate> findRecurring(
    Iterable<FinanceTxn> txns, {
    int minOccurrences = 3,
  }) {
    final groups = <String, List<FinanceTxn>>{};
    for (final t in txns) {
      if (t.kind != TxnKind.expense) continue;
      final label = (t.merchant?.trim().isNotEmpty ?? false)
          ? t.merchant!.trim()
          : '';
      if (label.isEmpty) continue;
      (groups[label.toLowerCase()] ??= []).add(t);
    }
    final out = <RecurringCandidate>[];
    groups.forEach((key, list) {
      if (list.length < minOccurrences) return;
      list.sort((a, b) => a.date.compareTo(b.date));
      final amounts = list.map((t) => t.amount).toList();
      final med = _median(amounts);
      if (med <= 0) return;
      if (amounts.any((a) => (a - med).abs() / med > 0.15)) return;
      final gaps = <int>[];
      for (var i = 1; i < list.length; i++) {
        gaps.add(_day(list[i].date).difference(_day(list[i - 1].date)).inDays);
      }
      final avgGap = gaps.reduce((a, b) => a + b) / gaps.length;
      final regular = gaps.every((g) => (g - avgGap).abs() <= math.max(3, avgGap * 0.2));
      final plausible = (avgGap >= 6 && avgGap <= 8) || (avgGap >= 26 && avgGap <= 35);
      if (!regular || !plausible) return;
      final last = list.last.date;
      out.add(RecurringCandidate(
        label: list.last.merchant!.trim(),
        typicalAmount: round2(med),
        occurrences: list.length,
        averageGapDays: avgGap.round(),
        lastSeen: last,
        nextExpected: _day(last).add(Duration(days: avgGap.round())),
      ));
    });
    out.sort((a, b) => a.nextExpected.compareTo(b.nextExpected));
    return out;
  }

  static double _median(List<double> v) {
    final s = [...v]..sort();
    final n = s.length;
    return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
  }
}
