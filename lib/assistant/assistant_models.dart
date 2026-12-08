import '../finance/finance_models.dart';

class BillInfo {
  final String title;
  final double amount;
  final DateTime due;
  final bool isIncome;
  const BillInfo(this.title, this.amount, this.due, {this.isIncome = false});
}

class GoalInfo {
  final String name;
  final double saved;
  final double target;
  const GoalInfo(this.name, this.saved, this.target);
}

class DebtInfo {
  final String name;
  final double remaining;
  final DateTime? due;
  final double monthlyPayment;
  const DebtInfo(this.name, this.remaining, this.due, this.monthlyPayment);
}

/// Everything the assistant is allowed to know, read from the user's data.
class FinanceSnapshot {
  final List<FinanceTxn> txns;
  final double? monthlyBudget;
  final double? totalBalance;
  final List<BillInfo> bills;
  final List<GoalInfo> goals;
  final List<DebtInfo> debts;

  const FinanceSnapshot({
    required this.txns,
    this.monthlyBudget,
    this.totalBalance,
    this.bills = const [],
    this.goals = const [],
    this.debts = const [],
  });
}

enum AssistantIntent {
  spentToday,
  spentThisWeek,
  spentThisMonth,
  topCategory,
  canAfford,
  canSave,
  projection,
  whyIncrease,
  whatToReduce,
  leftThisMonth,
  upcomingBills,
  balance,
  goals,
  debts,
  unusual,
  help,
  unknown,
}

class AssistantAnswer {
  final AssistantIntent intent;
  final String text;
  final List<String> followUps;
  final bool needsData;
  const AssistantAnswer(this.intent, this.text,
      {this.followUps = const [], this.needsData = false});
}
