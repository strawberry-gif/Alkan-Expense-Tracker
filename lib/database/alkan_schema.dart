import 'package:sqflite/sqflite.dart';

/// Schema v3/v4: additive only. Existing tables/rows are never altered or
/// dropped, so upgrading preserves all user data.
class AlkanSchema {
  AlkanSchema._();

  static const int version = 4;

  static const List<String> userTables = [
    'wallets',
    'wallet_transfers',
    'savings_goals',
    'recurring_rules',
    'debts',
    'ai_chat',
  ];

  static Future<void> createAll(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS wallets (
        local_id        INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id         TEXT NOT NULL,
        name            TEXT NOT NULL,
        type            TEXT NOT NULL,
        opening_balance REAL NOT NULL DEFAULT 0,
        archived        INTEGER NOT NULL DEFAULT 0,
        created_at      TEXT NOT NULL,
        updated_at      TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS wallet_transfers (
        local_id       INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id        TEXT NOT NULL,
        from_wallet_id INTEGER NOT NULL,
        to_wallet_id   INTEGER NOT NULL,
        amount         REAL NOT NULL,
        note           TEXT,
        transfer_date  TEXT NOT NULL,
        created_at     TEXT NOT NULL
      )
    ''');
    // Links an existing expense/income row (by client_uuid) to a wallet
    // without altering the synced expenses/income tables.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS txn_wallet (
        kind      TEXT NOT NULL,
        txn_uuid  TEXT NOT NULL,
        wallet_id INTEGER NOT NULL,
        PRIMARY KEY (kind, txn_uuid)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS savings_goals (
        local_id      INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id       TEXT NOT NULL,
        name          TEXT NOT NULL,
        target_amount REAL NOT NULL,
        deadline      TEXT,
        completed_at  TEXT,
        archived      INTEGER NOT NULL DEFAULT 0,
        created_at    TEXT NOT NULL,
        updated_at    TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS goal_contributions (
        local_id       INTEGER PRIMARY KEY AUTOINCREMENT,
        goal_id        INTEGER NOT NULL,
        amount         REAL NOT NULL,
        wallet_id      INTEGER,
        note           TEXT,
        contributed_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_rules (
        local_id      INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id       TEXT NOT NULL,
        title         TEXT NOT NULL,
        kind          TEXT NOT NULL,
        amount        REAL NOT NULL,
        category      TEXT NOT NULL,
        wallet_id     INTEGER,
        frequency     TEXT NOT NULL,
        next_due      TEXT NOT NULL,
        reminder_days INTEGER NOT NULL DEFAULT 3,
        active        INTEGER NOT NULL DEFAULT 1,
        created_at    TEXT NOT NULL,
        updated_at    TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS debts (
        local_id        INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id         TEXT NOT NULL,
        name            TEXT NOT NULL,
        creditor        TEXT,
        principal       REAL NOT NULL,
        monthly_payment REAL NOT NULL DEFAULT 0,
        due_date        TEXT,
        closed_at       TEXT,
        created_at      TEXT NOT NULL,
        updated_at      TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS debt_payments (
        local_id INTEGER PRIMARY KEY AUTOINCREMENT,
        debt_id  INTEGER NOT NULL,
        amount   REAL NOT NULL,
        note     TEXT,
        paid_at  TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ai_chat (
        local_id   INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id    TEXT NOT NULL,
        role       TEXT NOT NULL,
        text       TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS receipts (
        txn_uuid   TEXT PRIMARY KEY,
        path       TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_wallets_user ON wallets(user_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_txn_wallet_wallet ON txn_wallet(wallet_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_recurring_user_due ON recurring_rules(user_id, next_due)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_goal_contrib_goal ON goal_contributions(goal_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_debt_pay_debt ON debt_payments(debt_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_chat_user ON ai_chat(user_id, created_at)');
  }
}
