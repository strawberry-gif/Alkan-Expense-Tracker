import 'package:shared_preferences/shared_preferences.dart';

import '../alerts/alert_rules.dart';
import '../assistant/assistant_models.dart';
import '../database/alkan_store.dart';
import '../database/sqlite_database.dart';
import '../finance/finance_adapters.dart';
import '../finance/finance_engine.dart';
import '../finance/finance_models.dart';
import '../models/alkan_models.dart';
import '../models/budget.dart';
import '../models/expense.dart';
import '../models/income.dart';

/// Everything screens need, read from the local database in one pass and
/// derived with [FinanceEngine]. Nothing here is mocked or cached.
class AppData {
  final DateTime now;
  final List<Expense> expenses;
  final List<Income> incomes;
  final List<Budget> budgets;
  final List<FinanceTxn> txns;
  final double? monthlyBudget;
  final double totalBalance;
  final List<WalletWithBalance> wallets;
  final List<SavingsGoal> goals;
  final List<RecurringRule> rules;
  final List<Debt> debts;
  final double totalSaved;
  final PeriodSummary month;
  final MonthForecast forecast;
  final List<CategoryTotal> categories;
  final List<double> last7; // oldest -> newest
  final List<BudgetStatus> budgetStatuses;
  final AlertPrefs alertPrefs;

  const AppData({
    required this.now,
    required this.expenses,
    required this.incomes,
    required this.budgets,
    required this.txns,
    required this.monthlyBudget,
    required this.totalBalance,
    required this.wallets,
    required this.goals,
    required this.rules,
    required this.debts,
    required this.totalSaved,
    required this.month,
    required this.forecast,
    required this.categories,
    required this.last7,
    required this.budgetStatuses,
    required this.alertPrefs,
  });

  bool get hasAnyTransactions => expenses.isNotEmpty || incomes.isNotEmpty;

  FinanceSnapshot get snapshot => FinanceSnapshot(
        txns: txns,
        monthlyBudget: monthlyBudget,
        totalBalance: totalBalance,
        bills: [
          for (final r in rules.where((r) => r.active))
            BillInfo(r.title, r.amount, r.nextDue, isIncome: r.isIncome),
        ],
        goals: [for (final g in goals) GoalInfo(g.name, g.saved, g.target)],
        debts: [
          for (final d in debts.where((d) => d.closedAt == null))
            DebtInfo(d.name, d.remaining, d.dueDate, d.monthlyPayment),
        ],
      );

  List<AlertItem> get alerts => AlertRules.build(
        now: now,
        budgets: budgetStatuses,
        bills: [
          for (final r in rules.where((r) => r.active && !r.isIncome))
            BillStatus(r.title, r.amount, r.nextDue, r.reminderDays),
        ],
        goals: [for (final g in goals) GoalStatus(g.name, g.saved, g.target)],
        txns: txns,
        prefs: alertPrefs,
      );

  List<RecurringRule> upcomingBills({int limit = 3}) {
    final list = rules.where((r) => r.active && !r.isIncome).toList()
      ..sort((a, b) => a.nextDue.compareTo(b.nextDue));
    return list.take(limit).toList();
  }
}

class AlertPrefsStore {
  AlertPrefsStore._();
  static const _k = 'alerts_';

  static Future<AlertPrefs> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      return AlertPrefs(
        budget: p.getBool('${_k}budget') ?? true,
        bills: p.getBool('${_k}bills') ?? true,
        goals: p.getBool('${_k}goals') ?? true,
        unusual: p.getBool('${_k}unusual') ?? true,
        recap: p.getBool('${_k}recap') ?? true,
      );
    } catch (_) {
      return const AlertPrefs();
    }
  }

  static Future<void> save(String key, bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('$_k$key', value);
  }
}

class AppDataService {
  AppDataService._();

  static Future<AppData> load({DateTime? now}) async {
    final n = now ?? DateTime.now();
    final db = SQLiteDatabase();
    final store = AlkanStore.instance;

    final expenses = await db.getAllExpenses();
    final incomes = await db.getAllIncome();
    final budgets = await db.getAllBudgets();
    final txns = FinanceAdapters.fromRecords(expenses: expenses, incomes: incomes);

    // Overall budget wins; otherwise the sum of category budgets. Never both
    // (that would double count).
    double? monthlyBudget;
    final overall = budgets.where((b) => b.category == null).toList();
    if (overall.isNotEmpty) {
      monthlyBudget = overall.first.amount;
    } else if (budgets.isNotEmpty) {
      monthlyBudget = budgets.fold<double>(0, (a, b) => a + b.amount);
    }
    if (monthlyBudget != null && monthlyBudget <= 0) monthlyBudget = null;

    final month = FinanceEngine.summarizeMonth(txns, n.year, n.month);
    final forecast = FinanceEngine.forecastMonth(txns, now: n, budget: monthlyBudget);
    final cats = FinanceEngine.categoryBreakdown(txns,
        from: DateTime(n.year, n.month), toExclusive: DateTime(n.year, n.month + 1));
    final catMap = {for (final c in cats) c.category: c.total};

    final today = DateTime(n.year, n.month, n.day);
    final last7 = <double>[];
    for (var i = 6; i >= 0; i--) {
      final d = today.subtract(Duration(days: i));
      last7.add(FinanceEngine.summarize(txns,
              from: d, toExclusive: d.add(const Duration(days: 1)))
          .expense);
    }

    final statuses = <BudgetStatus>[
      for (final b in budgets)
        if (b.amount > 0)
          BudgetStatus(b.category, b.amount,
              b.category == null ? month.expense : (catMap[b.category] ?? 0)),
    ];

    return AppData(
      now: n,
      expenses: expenses,
      incomes: incomes,
      budgets: budgets,
      txns: txns,
      monthlyBudget: monthlyBudget,
      totalBalance: await store.totalBalance(),
      wallets: await store.walletsWithBalances(),
      goals: await store.goals(),
      rules: await store.recurring(),
      debts: await store.debts(),
      totalSaved: await store.totalSaved(),
      month: month,
      forecast: forecast,
      categories: cats,
      last7: last7,
      budgetStatuses: statuses,
      alertPrefs: await AlertPrefsStore.load(),
    );
  }
}
