import '../finance/finance_engine.dart';
import '../finance/finance_models.dart';

enum AlertKind { budget, bill, goal, unusual, recap }

enum AlertSeverity { info, warning, critical, positive }

class AlertItem {
  final String id; // stable, so dismissals/dedupe work
  final AlertKind kind;
  final AlertSeverity severity;
  final String title;
  final String body;
  const AlertItem(this.id, this.kind, this.severity, this.title, this.body);
}

class BudgetStatus {
  final String? category; // null = overall
  final double limit;
  final double spent;
  const BudgetStatus(this.category, this.limit, this.spent);
}

class BillStatus {
  final String title;
  final double amount;
  final DateTime due;
  final int reminderDays;
  const BillStatus(this.title, this.amount, this.due, this.reminderDays);
}

class GoalStatus {
  final String name;
  final double saved;
  final double target;
  const GoalStatus(this.name, this.saved, this.target);
}

/// User-controlled switches (persisted by the settings screen).
class AlertPrefs {
  final bool budget;
  final bool bills;
  final bool goals;
  final bool unusual;
  final bool recap;
  const AlertPrefs({
    this.budget = true,
    this.bills = true,
    this.goals = true,
    this.unusual = true,
    this.recap = true,
  });
}

String _p(double v) => '₱${v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',')}';

/// Pure rules that turn real data into a short, non-spammy list of alerts.
class AlertRules {
  AlertRules._();

  static List<AlertItem> build({
    required DateTime now,
    required List<BudgetStatus> budgets,
    required List<BillStatus> bills,
    required List<GoalStatus> goals,
    required List<FinanceTxn> txns,
    AlertPrefs prefs = const AlertPrefs(),
  }) {
    final out = <AlertItem>[];
    final today = DateTime(now.year, now.month, now.day);
    final ym = '${now.year}-${now.month}';

    if (prefs.budget) {
      for (final b in budgets) {
        if (b.limit <= 0) continue;
        final name = b.category ?? 'Overall';
        final ratio = b.spent / b.limit;
        if (ratio > 1) {
          out.add(AlertItem('budget-over-$name-$ym', AlertKind.budget, AlertSeverity.critical,
              '$name budget exceeded',
              'You\'re ${_p(b.spent - b.limit)} over your ${_p(b.limit)} limit. Small adjustments can still help.'));
        } else if (ratio >= 0.8) {
          out.add(AlertItem('budget-near-$name-$ym', AlertKind.budget, AlertSeverity.warning,
              '$name budget almost used',
              '${(ratio * 100).round()}% used, ${_p(b.limit - b.spent)} left.'));
        }
      }
    }

    if (prefs.bills) {
      for (final bill in bills) {
        final due = DateTime(bill.due.year, bill.due.month, bill.due.day);
        final days = due.difference(today).inDays;
        if (days < 0) {
          out.add(AlertItem('bill-overdue-${bill.title}-${bill.due.toIso8601String()}', AlertKind.bill,
              AlertSeverity.critical, '${bill.title} is overdue',
              '${_p(bill.amount)} was due ${-days} day${days == -1 ? '' : 's'} ago.'));
        } else if (days <= bill.reminderDays) {
          final when = days == 0 ? 'today' : days == 1 ? 'tomorrow' : 'in $days days';
          out.add(AlertItem('bill-due-${bill.title}-${bill.due.toIso8601String()}', AlertKind.bill,
              AlertSeverity.warning, '${bill.title} due $when', '${_p(bill.amount)} is coming up.'));
        }
      }
    }

    if (prefs.goals) {
      for (final g in goals) {
        if (g.target <= 0) continue;
        final r = g.saved / g.target;
        if (r >= 1) {
          out.add(AlertItem('goal-done-${g.name}', AlertKind.goal, AlertSeverity.positive,
              '${g.name} reached', 'You hit your ${_p(g.target)} goal.'));
        } else if (r >= 0.75) {
          out.add(AlertItem('goal-75-${g.name}', AlertKind.goal, AlertSeverity.positive,
              '${g.name} is 75% there', '${_p(g.target - g.saved)} to go.'));
        } else if (r >= 0.5) {
          out.add(AlertItem('goal-50-${g.name}', AlertKind.goal, AlertSeverity.positive,
              '${g.name} is halfway', '${_p(g.target - g.saved)} to go.'));
        }
      }
    }

    if (prefs.unusual) {
      final large = FinanceEngine.detectLargeTransactions(txns,
          since: today.subtract(const Duration(days: 7)));
      for (final a in large.take(2)) {
        out.add(AlertItem('unusual-${a.txnId}', AlertKind.unusual, AlertSeverity.info,
            'Unusual ${a.category} expense', a.reason));
      }
      for (final a in FinanceEngine.detectCategorySpikes(txns, now: now).take(2)) {
        out.add(AlertItem('spike-${a.category}-$ym', AlertKind.unusual, AlertSeverity.info,
            '${a.category} is running high', a.reason));
      }
    }

    // Weekly recap shows on Mondays only (one per week, never spammy).
    if (prefs.recap && now.weekday == DateTime.monday) {
      final thisMon = today;
      final lastMon = thisMon.subtract(const Duration(days: 7));
      final prevMon = thisMon.subtract(const Duration(days: 14));
      final last = FinanceEngine.summarize(txns, from: lastMon, toExclusive: thisMon).expense;
      final prev = FinanceEngine.summarize(txns, from: prevMon, toExclusive: lastMon).expense;
      if (last > 0 || prev > 0) {
        final delta = last - prev;
        final cmp = prev <= 0
            ? ''
            : delta > 0
                ? ' That\'s ${_p(delta)} more than the week before.'
                : delta < 0
                    ? ' That\'s ${_p(-delta)} less than the week before.'
                    : ' Same as the week before.';
        out.add(AlertItem('recap-${thisMon.toIso8601String()}', AlertKind.recap, AlertSeverity.info,
            'Your week in review', 'Last week you spent ${_p(last)}.$cmp'));
      }
    }

    const rank = {
      AlertSeverity.critical: 0,
      AlertSeverity.warning: 1,
      AlertSeverity.info: 2,
      AlertSeverity.positive: 3,
    };
    out.sort((a, b) => rank[a.severity]!.compareTo(rank[b.severity]!));
    return out;
  }
}
