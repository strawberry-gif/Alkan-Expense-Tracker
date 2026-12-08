/// Models for the v3 schema (wallets, goals, recurring/bills, debts, chat).
/// These tables are local-only for now (not part of the server sync queue).
library;

DateTime _d(Object? v) => DateTime.parse(v as String);
String _s(DateTime d) => d.toIso8601String();
double _n(Object? v) => (v as num?)?.toDouble() ?? 0;

class WalletType {
  static const cash = 'cash';
  static const ewallet = 'ewallet';
  static const bank = 'bank';
  static const savings = 'savings';
  static const other = 'other';
  static const all = [cash, ewallet, bank, savings, other];
  static String label(String t) => switch (t) {
        cash => 'Cash',
        ewallet => 'E-wallet',
        bank => 'Bank account',
        savings => 'Savings account',
        _ => 'Other',
      };
}

class Wallet {
  final int? localId;
  final String name;
  final String type;
  final double openingBalance;
  final bool archived;
  final DateTime createdAt;

  const Wallet({
    this.localId,
    required this.name,
    required this.type,
    this.openingBalance = 0,
    this.archived = false,
    required this.createdAt,
  });

  factory Wallet.fromMap(Map<String, Object?> m) => Wallet(
        localId: m['local_id'] as int?,
        name: m['name'] as String,
        type: m['type'] as String,
        openingBalance: _n(m['opening_balance']),
        archived: (m['archived'] as int? ?? 0) == 1,
        createdAt: _d(m['created_at']),
      );

  Map<String, Object?> toMap() => {
        if (localId != null) 'local_id': localId,
        'name': name,
        'type': type,
        'opening_balance': openingBalance,
        'archived': archived ? 1 : 0,
        'created_at': _s(createdAt),
        'updated_at': _s(DateTime.now()),
      };
}

class WalletWithBalance {
  final Wallet wallet;
  final double balance;
  const WalletWithBalance(this.wallet, this.balance);
}

class WalletTransfer {
  final int? localId;
  final int fromWalletId;
  final int toWalletId;
  final double amount;
  final String? note;
  final DateTime date;

  const WalletTransfer({
    this.localId,
    required this.fromWalletId,
    required this.toWalletId,
    required this.amount,
    this.note,
    required this.date,
  });

  factory WalletTransfer.fromMap(Map<String, Object?> m) => WalletTransfer(
        localId: m['local_id'] as int?,
        fromWalletId: m['from_wallet_id'] as int,
        toWalletId: m['to_wallet_id'] as int,
        amount: _n(m['amount']),
        note: m['note'] as String?,
        date: _d(m['transfer_date']),
      );
}

class SavingsGoal {
  final int? localId;
  final String name;
  final double target;
  final DateTime? deadline;
  final DateTime? completedAt;
  final bool archived;
  final DateTime createdAt;
  final double saved; // computed from contributions

  const SavingsGoal({
    this.localId,
    required this.name,
    required this.target,
    this.deadline,
    this.completedAt,
    this.archived = false,
    required this.createdAt,
    this.saved = 0,
  });

  double get progress => target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);
  bool get reached => target > 0 && saved >= target;
  double get remaining => (target - saved).clamp(0.0, double.infinity);

  factory SavingsGoal.fromMap(Map<String, Object?> m) => SavingsGoal(
        localId: m['local_id'] as int?,
        name: m['name'] as String,
        target: _n(m['target_amount']),
        deadline: m['deadline'] == null ? null : _d(m['deadline']),
        completedAt: m['completed_at'] == null ? null : _d(m['completed_at']),
        archived: (m['archived'] as int? ?? 0) == 1,
        createdAt: _d(m['created_at']),
        saved: _n(m['saved']),
      );

  Map<String, Object?> toMap() => {
        if (localId != null) 'local_id': localId,
        'name': name,
        'target_amount': target,
        'deadline': deadline == null ? null : _s(deadline!),
        'completed_at': completedAt == null ? null : _s(completedAt!),
        'archived': archived ? 1 : 0,
        'created_at': _s(createdAt),
        'updated_at': _s(DateTime.now()),
      };
}

enum WalletEntryKind { expense, income, transferIn, transferOut, goal }

/// One line in a wallet's activity (signed amount: + adds to the wallet).
class WalletEntry {
  final WalletEntryKind kind;
  final String title;
  final String? subtitle;
  final double amount;
  final DateTime date;
  const WalletEntry(this.kind, this.title, this.subtitle, this.amount, this.date);
}

class GoalContribution {
  final int? localId;
  final int goalId;
  final double amount;
  final int? walletId;
  final String? note;
  final DateTime date;

  const GoalContribution({
    this.localId,
    required this.goalId,
    required this.amount,
    this.walletId,
    this.note,
    required this.date,
  });

  factory GoalContribution.fromMap(Map<String, Object?> m) => GoalContribution(
        localId: m['local_id'] as int?,
        goalId: m['goal_id'] as int,
        amount: _n(m['amount']),
        walletId: m['wallet_id'] as int?,
        note: m['note'] as String?,
        date: _d(m['contributed_at']),
      );
}

class Frequency {
  static const weekly = 'weekly';
  static const monthly = 'monthly';
  static const yearly = 'yearly';
  static const all = [weekly, monthly, yearly];
  static String label(String f) => switch (f) {
        weekly => 'Weekly',
        yearly => 'Yearly',
        _ => 'Monthly',
      };

  /// Next occurrence after [from]. Month/year steps clamp to the last day of
  /// the target month (Jan 31 -> Feb 28).
  static DateTime next(DateTime from, String f) {
    switch (f) {
      case weekly:
        return DateTime(from.year, from.month, from.day + 7);
      case yearly:
        return _clamped(from.year + 1, from.month, from.day);
      default:
        return _clamped(from.year, from.month + 1, from.day);
    }
  }

  static DateTime _clamped(int y, int m, int d) {
    final first = DateTime(y, m);
    final last = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, d > last ? last : d);
  }
}

class RecurringRule {
  final int? localId;
  final String title;
  final String kind; // 'expense' (bill/subscription) | 'income'
  final double amount;
  final String category;
  final int? walletId;
  final String frequency;
  final DateTime nextDue;
  final int reminderDays;
  final bool active;
  final DateTime createdAt;

  const RecurringRule({
    this.localId,
    required this.title,
    required this.kind,
    required this.amount,
    required this.category,
    this.walletId,
    required this.frequency,
    required this.nextDue,
    this.reminderDays = 3,
    this.active = true,
    required this.createdAt,
  });

  bool get isIncome => kind == 'income';

  int daysUntilDue(DateTime now) {
    final a = DateTime(now.year, now.month, now.day);
    final b = DateTime(nextDue.year, nextDue.month, nextDue.day);
    return b.difference(a).inDays;
  }

  RecurringRule copyWith({DateTime? nextDue, bool? active}) => RecurringRule(
        localId: localId,
        title: title,
        kind: kind,
        amount: amount,
        category: category,
        walletId: walletId,
        frequency: frequency,
        nextDue: nextDue ?? this.nextDue,
        reminderDays: reminderDays,
        active: active ?? this.active,
        createdAt: createdAt,
      );

  factory RecurringRule.fromMap(Map<String, Object?> m) => RecurringRule(
        localId: m['local_id'] as int?,
        title: m['title'] as String,
        kind: m['kind'] as String,
        amount: _n(m['amount']),
        category: m['category'] as String,
        walletId: m['wallet_id'] as int?,
        frequency: m['frequency'] as String,
        nextDue: _d(m['next_due']),
        reminderDays: m['reminder_days'] as int? ?? 3,
        active: (m['active'] as int? ?? 1) == 1,
        createdAt: _d(m['created_at']),
      );

  Map<String, Object?> toMap() => {
        if (localId != null) 'local_id': localId,
        'title': title,
        'kind': kind,
        'amount': amount,
        'category': category,
        'wallet_id': walletId,
        'frequency': frequency,
        'next_due': _s(nextDue),
        'reminder_days': reminderDays,
        'active': active ? 1 : 0,
        'created_at': _s(createdAt),
        'updated_at': _s(DateTime.now()),
      };
}

class Debt {
  final int? localId;
  final String name;
  final String? creditor;
  final double principal;
  final double monthlyPayment;
  final DateTime? dueDate;
  final DateTime? closedAt;
  final DateTime createdAt;
  final double paid; // computed

  const Debt({
    this.localId,
    required this.name,
    this.creditor,
    required this.principal,
    this.monthlyPayment = 0,
    this.dueDate,
    this.closedAt,
    required this.createdAt,
    this.paid = 0,
  });

  double get remaining => (principal - paid).clamp(0.0, double.infinity);
  double get progress => principal <= 0 ? 0 : (paid / principal).clamp(0.0, 1.0);
  bool get settled => principal > 0 && paid >= principal;

  factory Debt.fromMap(Map<String, Object?> m) => Debt(
        localId: m['local_id'] as int?,
        name: m['name'] as String,
        creditor: m['creditor'] as String?,
        principal: _n(m['principal']),
        monthlyPayment: _n(m['monthly_payment']),
        dueDate: m['due_date'] == null ? null : _d(m['due_date']),
        closedAt: m['closed_at'] == null ? null : _d(m['closed_at']),
        createdAt: _d(m['created_at']),
        paid: _n(m['paid']),
      );

  Map<String, Object?> toMap() => {
        if (localId != null) 'local_id': localId,
        'name': name,
        'creditor': creditor,
        'principal': principal,
        'monthly_payment': monthlyPayment,
        'due_date': dueDate == null ? null : _s(dueDate!),
        'closed_at': closedAt == null ? null : _s(closedAt!),
        'created_at': _s(createdAt),
        'updated_at': _s(DateTime.now()),
      };
}

class DebtPayment {
  final int? localId;
  final int debtId;
  final double amount;
  final String? note;
  final DateTime date;

  const DebtPayment({
    this.localId,
    required this.debtId,
    required this.amount,
    this.note,
    required this.date,
  });

  factory DebtPayment.fromMap(Map<String, Object?> m) => DebtPayment(
        localId: m['local_id'] as int?,
        debtId: m['debt_id'] as int,
        amount: _n(m['amount']),
        note: m['note'] as String?,
        date: _d(m['paid_at']),
      );
}

class ChatMessage {
  final int? localId;
  final bool fromUser;
  final String text;
  final DateTime createdAt;

  const ChatMessage({
    this.localId,
    required this.fromUser,
    required this.text,
    required this.createdAt,
  });

  factory ChatMessage.fromMap(Map<String, Object?> m) => ChatMessage(
        localId: m['local_id'] as int?,
        fromUser: m['role'] == 'user',
        text: m['text'] as String,
        createdAt: _d(m['created_at']),
      );
}
