import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../finance/finance_engine.dart';
import '../models/alkan_models.dart';
import '../models/expense.dart';
import '../models/income.dart';
import 'sqlite_database.dart';

class GoalContributeResult {
  final double saved;
  final bool justReached;
  const GoalContributeResult(this.saved, this.justReached);
}

class StoreException implements Exception {
  final String message;
  StoreException(this.message);
  @override
  String toString() => message;
}

/// Data access for the v3 tables. All reads are scoped to the active user and
/// all balances are derived from rows (nothing is cached or invented).
class AlkanStore {
  AlkanStore._();
  static final AlkanStore instance = AlkanStore._();

  final SQLiteDatabase _sql = SQLiteDatabase();
  static const _uuid = Uuid();

  String get _uid => _sql.activeUserId ?? 'local_user';
  Future<Database> get _db => _sql.database;

  static double _n(Object? v) => (v as num?)?.toDouble() ?? 0;

  // ── Wallets ─────────────────────────────────────────────────────────────

  Future<int> createWallet(Wallet w) async {
    final db = await _db;
    final map = w.toMap()..['user_id'] = _uid;
    return db.insert('wallets', map);
  }

  Future<void> updateWallet(Wallet w) async {
    final db = await _db;
    await db.update('wallets', w.toMap(),
        where: 'local_id = ? AND user_id = ?', whereArgs: [w.localId, _uid]);
  }

  Future<void> setWalletArchived(int id, bool archived) async {
    final db = await _db;
    await db.update(
        'wallets', {'archived': archived ? 1 : 0, 'updated_at': DateTime.now().toIso8601String()},
        where: 'local_id = ? AND user_id = ?', whereArgs: [id, _uid]);
  }

  Future<List<Wallet>> wallets({bool includeArchived = false}) async {
    final db = await _db;
    final rows = await db.query('wallets',
        where: includeArchived ? 'user_id = ?' : 'user_id = ? AND archived = 0',
        whereArgs: [_uid],
        orderBy: 'created_at ASC');
    return rows.map(Wallet.fromMap).toList();
  }

  Future<double> _sumLinked(Database db, String kind, int walletId) async {
    final table = kind == 'income' ? 'income' : 'expenses';
    final r = await db.rawQuery(
      'SELECT COALESCE(SUM(t.amount),0) AS s FROM $table t '
      'JOIN txn_wallet w ON w.kind = ? AND w.txn_uuid = t.client_uuid '
      'WHERE t.deleted_at IS NULL AND t.user_id = ? AND w.wallet_id = ?',
      [kind, _uid, walletId],
    );
    return _n(r.first['s']);
  }

  Future<double> _sumWhere(Database db, String sql, List<Object?> args) async {
    final r = await db.rawQuery(sql, args);
    return _n(r.first.values.first);
  }

  /// Balance = opening + linked income - linked expenses + transfers in
  /// - transfers out - goal contributions taken from this wallet.
  Future<double> walletBalance(Wallet w) async {
    final db = await _db;
    final id = w.localId!;
    final income = await _sumLinked(db, 'income', id);
    final expense = await _sumLinked(db, 'expense', id);
    final tin = await _sumWhere(db,
        'SELECT COALESCE(SUM(amount),0) FROM wallet_transfers WHERE user_id = ? AND to_wallet_id = ?',
        [_uid, id]);
    final tout = await _sumWhere(db,
        'SELECT COALESCE(SUM(amount),0) FROM wallet_transfers WHERE user_id = ? AND from_wallet_id = ?',
        [_uid, id]);
    final goals = await _sumWhere(db,
        'SELECT COALESCE(SUM(c.amount),0) FROM goal_contributions c '
        'JOIN savings_goals g ON g.local_id = c.goal_id '
        'WHERE g.user_id = ? AND c.wallet_id = ?',
        [_uid, id]);
    return FinanceEngine.accountBalance(
      opening: w.openingBalance,
      income: income,
      expense: expense,
      transferIn: tin,
      transferOut: tout + goals,
    );
  }

  Future<List<WalletWithBalance>> walletsWithBalances(
      {bool includeArchived = false}) async {
    final list = await wallets(includeArchived: includeArchived);
    final out = <WalletWithBalance>[];
    for (final w in list) {
      out.add(WalletWithBalance(w, await walletBalance(w)));
    }
    return out;
  }

  /// Everything the user has: wallet opening balances + all income - all
  /// expenses. Transfers cancel out, so they never change this number.
  Future<double> totalBalance() async {
    final db = await _db;
    final opening = await _sumWhere(db,
        'SELECT COALESCE(SUM(opening_balance),0) FROM wallets WHERE user_id = ? AND archived = 0',
        [_uid]);
    final inc = await _sumWhere(db,
        'SELECT COALESCE(SUM(amount),0) FROM income WHERE deleted_at IS NULL AND user_id = ?',
        [_uid]);
    final exp = await _sumWhere(db,
        'SELECT COALESCE(SUM(amount),0) FROM expenses WHERE deleted_at IS NULL AND user_id = ?',
        [_uid]);
    return FinanceEngine.round2(opening + inc - exp);
  }

  Future<void> transfer({
    required int fromWalletId,
    required int toWalletId,
    required double amount,
    String? note,
    DateTime? date,
  }) async {
    if (fromWalletId == toWalletId) {
      throw StoreException('Choose two different wallets.');
    }
    if (!(amount > 0)) throw StoreException('Enter an amount greater than zero.');
    final db = await _db;
    final now = DateTime.now();
    await db.insert('wallet_transfers', {
      'user_id': _uid,
      'from_wallet_id': fromWalletId,
      'to_wallet_id': toWalletId,
      'amount': amount,
      'note': note,
      'transfer_date': (date ?? now).toIso8601String(),
      'created_at': now.toIso8601String(),
    });
  }

  Future<List<WalletTransfer>> transfers({int limit = 50}) async {
    final db = await _db;
    final rows = await db.query('wallet_transfers',
        where: 'user_id = ?',
        whereArgs: [_uid],
        orderBy: 'transfer_date DESC',
        limit: limit);
    return rows.map(WalletTransfer.fromMap).toList();
  }

  /// Everything that moved this wallet's balance, newest first. Amounts are
  /// signed: + increases the balance, - decreases it.
  Future<List<WalletEntry>> walletActivity(int walletId, {int limit = 100}) async {
    final db = await _db;
    final out = <WalletEntry>[];

    final exp = await db.rawQuery(
      'SELECT t.merchant, t.category, t.description, t.amount, t.expense_date AS d FROM expenses t '
      'JOIN txn_wallet w ON w.kind = ? AND w.txn_uuid = t.client_uuid '
      'WHERE t.deleted_at IS NULL AND t.user_id = ? AND w.wallet_id = ?',
      ['expense', _uid, walletId],
    );
    for (final r in exp) {
      final m = (r['merchant'] as String?)?.trim();
      out.add(WalletEntry(
        WalletEntryKind.expense,
        (m != null && m.isNotEmpty) ? m : r['category'] as String,
        r['category'] as String,
        -_n(r['amount']),
        DateTime.parse(r['d'] as String),
      ));
    }

    final inc = await db.rawQuery(
      'SELECT t.source, t.description, t.amount, t.income_date AS d FROM income t '
      'JOIN txn_wallet w ON w.kind = ? AND w.txn_uuid = t.client_uuid '
      'WHERE t.deleted_at IS NULL AND t.user_id = ? AND w.wallet_id = ?',
      ['income', _uid, walletId],
    );
    for (final r in inc) {
      out.add(WalletEntry(WalletEntryKind.income, r['source'] as String, null,
          _n(r['amount']), DateTime.parse(r['d'] as String)));
    }

    final tr = await db.rawQuery(
      'SELECT t.amount, t.transfer_date AS d, t.from_wallet_id AS f, t.to_wallet_id AS o, '
      'fw.name AS fname, tw.name AS tname FROM wallet_transfers t '
      'LEFT JOIN wallets fw ON fw.local_id = t.from_wallet_id '
      'LEFT JOIN wallets tw ON tw.local_id = t.to_wallet_id '
      'WHERE t.user_id = ? AND (t.from_wallet_id = ? OR t.to_wallet_id = ?)',
      [_uid, walletId, walletId],
    );
    for (final r in tr) {
      final incoming = r['o'] == walletId;
      out.add(WalletEntry(
        incoming ? WalletEntryKind.transferIn : WalletEntryKind.transferOut,
        incoming ? 'From ${r['fname'] ?? 'another wallet'}' : 'To ${r['tname'] ?? 'another wallet'}',
        'Transfer',
        incoming ? _n(r['amount']) : -_n(r['amount']),
        DateTime.parse(r['d'] as String),
      ));
    }

    final goals = await db.rawQuery(
      'SELECT g.name, c.amount, c.contributed_at AS d FROM goal_contributions c '
      'JOIN savings_goals g ON g.local_id = c.goal_id '
      'WHERE g.user_id = ? AND c.wallet_id = ?',
      [_uid, walletId],
    );
    for (final r in goals) {
      out.add(WalletEntry(WalletEntryKind.goal, 'Saved for ${r['name']}', 'Savings goal',
          -_n(r['amount']), DateTime.parse(r['d'] as String)));
    }

    out.sort((a, b) => b.date.compareTo(a.date));
    return out.take(limit).toList();
  }

  Future<void> linkTxn(String kind, String uuid, int? walletId) async {
    final db = await _db;
    if (walletId == null) {
      await db.delete('txn_wallet',
          where: 'kind = ? AND txn_uuid = ?', whereArgs: [kind, uuid]);
      return;
    }
    await db.insert('txn_wallet',
        {'kind': kind, 'txn_uuid': uuid, 'wallet_id': walletId},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// 'expense:<uuid>' / 'income:<uuid>' -> wallet id, for list screens.
  Future<Map<String, int>> walletLinks() async {
    final db = await _db;
    final rows = await db.query('txn_wallet');
    return {for (final r in rows) '${r['kind']}:${r['txn_uuid']}': r['wallet_id'] as int};
  }

  Future<int?> walletIdFor(String kind, String uuid) async {
    final db = await _db;
    final r = await db.query('txn_wallet',
        where: 'kind = ? AND txn_uuid = ?', whereArgs: [kind, uuid], limit: 1);
    return r.isEmpty ? null : r.first['wallet_id'] as int?;
  }

  // ── Goals ───────────────────────────────────────────────────────────────

  static const _goalSelect =
      'SELECT g.*, (SELECT COALESCE(SUM(c.amount),0) FROM goal_contributions c '
      'WHERE c.goal_id = g.local_id) AS saved FROM savings_goals g ';

  Future<List<SavingsGoal>> goals() async {
    final db = await _db;
    final rows = await db.rawQuery(
        '$_goalSelect WHERE g.user_id = ? AND g.archived = 0 ORDER BY g.completed_at IS NOT NULL, g.created_at DESC',
        [_uid]);
    return rows.map(SavingsGoal.fromMap).toList();
  }

  Future<int> createGoal(SavingsGoal g) async {
    final db = await _db;
    final map = g.toMap()..['user_id'] = _uid;
    return db.insert('savings_goals', map);
  }

  Future<void> deleteGoal(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('goal_contributions', where: 'goal_id = ?', whereArgs: [id]);
      await txn.delete('savings_goals',
          where: 'local_id = ? AND user_id = ?', whereArgs: [id, _uid]);
    });
  }

  Future<GoalContributeResult> contribute({
    required int goalId,
    required double amount,
    int? walletId,
    String? note,
  }) async {
    if (!(amount > 0)) throw StoreException('Enter an amount greater than zero.');
    final db = await _db;
    late GoalContributeResult result;
    await db.transaction((txn) async {
      final before = await txn.rawQuery(
          '$_goalSelect WHERE g.local_id = ? AND g.user_id = ?', [goalId, _uid]);
      if (before.isEmpty) throw StoreException('Goal not found.');
      final goal = SavingsGoal.fromMap(before.first);
      await txn.insert('goal_contributions', {
        'goal_id': goalId,
        'amount': amount,
        'wallet_id': walletId,
        'note': note,
        'contributed_at': DateTime.now().toIso8601String(),
      });
      final saved = goal.saved + amount;
      final reached = goal.target > 0 && saved >= goal.target;
      final first = reached && goal.completedAt == null;
      if (first) {
        await txn.update(
            'savings_goals',
            {
              'completed_at': DateTime.now().toIso8601String(),
              'updated_at': DateTime.now().toIso8601String(),
            },
            where: 'local_id = ?',
            whereArgs: [goalId]);
      }
      result = GoalContributeResult(saved, first);
    });
    return result;
  }

  Future<List<GoalContribution>> contributions(int goalId) async {
    final db = await _db;
    final rows = await db.query('goal_contributions',
        where: 'goal_id = ?', whereArgs: [goalId], orderBy: 'contributed_at DESC');
    return rows.map(GoalContribution.fromMap).toList();
  }

  Future<double> totalSaved() async {
    final db = await _db;
    return _sumWhere(db,
        'SELECT COALESCE(SUM(c.amount),0) FROM goal_contributions c '
        'JOIN savings_goals g ON g.local_id = c.goal_id WHERE g.user_id = ? AND g.archived = 0',
        [_uid]);
  }

  // ── Recurring / bills ───────────────────────────────────────────────────

  Future<List<RecurringRule>> recurring({bool activeOnly = false}) async {
    final db = await _db;
    final rows = await db.query('recurring_rules',
        where: activeOnly ? 'user_id = ? AND active = 1' : 'user_id = ?',
        whereArgs: [_uid],
        orderBy: 'next_due ASC');
    return rows.map(RecurringRule.fromMap).toList();
  }

  Future<int> saveRecurring(RecurringRule r) async {
    final db = await _db;
    final map = r.toMap()..['user_id'] = _uid;
    if (r.localId == null) return db.insert('recurring_rules', map);
    await db.update('recurring_rules', map,
        where: 'local_id = ? AND user_id = ?', whereArgs: [r.localId, _uid]);
    return r.localId!;
  }

  Future<void> deleteRecurring(int id) async {
    final db = await _db;
    await db.delete('recurring_rules',
        where: 'local_id = ? AND user_id = ?', whereArgs: [id, _uid]);
  }

  /// Records the bill/income as a real transaction (so every total, budget
  /// and forecast sees it) and moves the rule to its next due date.
  Future<void> markRecurringDone(RecurringRule r) async {
    final now = DateTime.now();
    final uuid = _uuid.v4();
    if (r.isIncome) {
      await _sql.insertIncome(Income(
        clientUuid: uuid,
        userId: '',
        amount: r.amount,
        source: r.category,
        description: r.title,
        incomeDate: now,
        createdAt: now,
        updatedAt: now,
      ));
    } else {
      await _sql.insertExpense(Expense(
        clientUuid: uuid,
        userId: '',
        amount: r.amount,
        category: r.category,
        description: r.title,
        merchant: r.title,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
      ));
    }
    await linkTxn(r.isIncome ? 'income' : 'expense', uuid, r.walletId);
    await saveRecurring(r.copyWith(nextDue: Frequency.next(r.nextDue, r.frequency)));
  }

  Future<void> skipRecurring(RecurringRule r) =>
      saveRecurring(r.copyWith(nextDue: Frequency.next(r.nextDue, r.frequency)));

  // ── Debts ───────────────────────────────────────────────────────────────

  static const _debtSelect =
      'SELECT d.*, (SELECT COALESCE(SUM(p.amount),0) FROM debt_payments p '
      'WHERE p.debt_id = d.local_id) AS paid FROM debts d ';

  Future<List<Debt>> debts() async {
    final db = await _db;
    final rows = await db.rawQuery(
        '$_debtSelect WHERE d.user_id = ? ORDER BY d.closed_at IS NOT NULL, d.due_date IS NULL, d.due_date ASC',
        [_uid]);
    return rows.map(Debt.fromMap).toList();
  }

  Future<int> saveDebt(Debt d) async {
    final db = await _db;
    final map = d.toMap()..['user_id'] = _uid;
    if (d.localId == null) return db.insert('debts', map);
    await db.update('debts', map,
        where: 'local_id = ? AND user_id = ?', whereArgs: [d.localId, _uid]);
    return d.localId!;
  }

  Future<void> deleteDebt(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('debt_payments', where: 'debt_id = ?', whereArgs: [id]);
      await txn.delete('debts', where: 'local_id = ? AND user_id = ?', whereArgs: [id, _uid]);
    });
  }

  /// Debt payments are tracked separately from expenses on purpose (the
  /// principal is not new spending). Returns true when the debt is settled.
  Future<bool> payDebt(int debtId, double amount, {String? note}) async {
    if (!(amount > 0)) throw StoreException('Enter an amount greater than zero.');
    final db = await _db;
    var settled = false;
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(
          '$_debtSelect WHERE d.local_id = ? AND d.user_id = ?', [debtId, _uid]);
      if (rows.isEmpty) throw StoreException('Debt not found.');
      final debt = Debt.fromMap(rows.first);
      await txn.insert('debt_payments', {
        'debt_id': debtId,
        'amount': amount,
        'note': note,
        'paid_at': DateTime.now().toIso8601String(),
      });
      settled = debt.paid + amount >= debt.principal;
      if (settled && debt.closedAt == null) {
        await txn.update(
            'debts',
            {
              'closed_at': DateTime.now().toIso8601String(),
              'updated_at': DateTime.now().toIso8601String(),
            },
            where: 'local_id = ?',
            whereArgs: [debtId]);
      }
    });
    return settled;
  }

  Future<List<DebtPayment>> debtPayments(int debtId) async {
    final db = await _db;
    final rows = await db.query('debt_payments',
        where: 'debt_id = ?', whereArgs: [debtId], orderBy: 'paid_at DESC');
    return rows.map(DebtPayment.fromMap).toList();
  }

  // ── Assistant chat history ──────────────────────────────────────────────

  Future<void> addChat({required bool fromUser, required String text}) async {
    final db = await _db;
    await db.insert('ai_chat', {
      'user_id': _uid,
      'role': fromUser ? 'user' : 'alkan',
      'text': text,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<ChatMessage>> chatHistory({int limit = 60}) async {
    final db = await _db;
    final rows = await db.query('ai_chat',
        where: 'user_id = ?',
        whereArgs: [_uid],
        orderBy: 'local_id DESC',
        limit: limit);
    return rows.reversed.map(ChatMessage.fromMap).toList();
  }

  Future<void> clearChat() async {
    final db = await _db;
    await db.delete('ai_chat', where: 'user_id = ?', whereArgs: [_uid]);
  }
}
