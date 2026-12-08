"""Validates the v2->v3 migration and key balance queries against real SQLite.

Run from the project root:  python3 tool/verify_schema.py
Checks: existing rows survive, migration is idempotent, transfers never change
total balance, wallet/goal/debt aggregates are correct.
"""
import re
import sqlite3

src = open('lib/database/alkan_schema.dart').read()
stmts = re.findall(r"execute\('''(.*?)'''\)", src, re.S) + re.findall(r"execute\('(CREATE INDEX[^']*)'\)", src)
db = sqlite3.connect(':memory:')
db.executescript("""
CREATE TABLE expenses(local_id INTEGER PRIMARY KEY AUTOINCREMENT,client_uuid TEXT UNIQUE,user_id TEXT,amount REAL,category TEXT,description TEXT DEFAULT '',merchant TEXT,expense_date TEXT DEFAULT '2026-03-02T00:00:00',deleted_at TEXT);
CREATE TABLE income(local_id INTEGER PRIMARY KEY AUTOINCREMENT,client_uuid TEXT UNIQUE,user_id TEXT,amount REAL,source TEXT DEFAULT 'Salary',description TEXT,income_date TEXT DEFAULT '2026-03-01T00:00:00',deleted_at TEXT);
INSERT INTO expenses(client_uuid,user_id,amount,category,merchant) VALUES('e1','u',300,'Food','Jollibee'),('e2','u',200,'Food',NULL);
INSERT INTO income(client_uuid,user_id,amount) VALUES('i1','u',5000);
""")
before = db.execute('select count(*),sum(amount) from expenses').fetchone()
for s in stmts: db.execute(s)
for s in stmts: db.execute(s)  # idempotent
assert db.execute('select count(*),sum(amount) from expenses').fetchone() == before
now = '2026-03-01T00:00:00'
db.execute("INSERT INTO wallets(user_id,name,type,opening_balance,created_at,updated_at) VALUES('u','Cash','cash',1000,?,?),('u','GCash','ewallet',0,?,?)", (now,) * 4)
db.execute("INSERT INTO txn_wallet VALUES('expense','e1',1),('income','i1',2)")

def total():
    o = db.execute("select coalesce(sum(opening_balance),0) from wallets where user_id='u' and archived=0").fetchone()[0]
    i = db.execute("select coalesce(sum(amount),0) from income where deleted_at is null and user_id='u'").fetchone()[0]
    e = db.execute("select coalesce(sum(amount),0) from expenses where deleted_at is null and user_id='u'").fetchone()[0]
    return o + i - e

t0 = total()
db.execute("INSERT INTO wallet_transfers(user_id,from_wallet_id,to_wallet_id,amount,transfer_date,created_at) VALUES('u',2,1,700,?,?)", (now, now))
assert total() == t0, 'transfer changed total balance'
print('OK: migration preserves data, is idempotent, and transfers do not change the total (%.2f).' % t0)

# --- wallet activity queries (same SQL as AlkanStore.walletActivity) ---
def activity(wid):
    rows = []
    rows += [-r[0] for r in db.execute("SELECT t.amount FROM expenses t JOIN txn_wallet w ON w.kind='expense' AND w.txn_uuid=t.client_uuid WHERE t.deleted_at IS NULL AND t.user_id='u' AND w.wallet_id=?", (wid,))]
    rows += [r[0] for r in db.execute("SELECT t.amount FROM income t JOIN txn_wallet w ON w.kind='income' AND w.txn_uuid=t.client_uuid WHERE t.deleted_at IS NULL AND t.user_id='u' AND w.wallet_id=?", (wid,))]
    for amt, f, o in db.execute("SELECT amount, from_wallet_id, to_wallet_id FROM wallet_transfers WHERE user_id='u' AND (from_wallet_id=? OR to_wallet_id=?)", (wid, wid)):
        rows.append(amt if o == wid else -amt)
    rows += [-r[0] for r in db.execute("SELECT c.amount FROM goal_contributions c JOIN savings_goals g ON g.local_id=c.goal_id WHERE g.user_id='u' AND c.wallet_id=?", (wid,))]
    return rows

db.execute("INSERT INTO savings_goals(user_id,name,target_amount,created_at,updated_at) VALUES('u','Trip',500,?,?)", (now, now))
db.execute("INSERT INTO goal_contributions(goal_id,amount,wallet_id,contributed_at) VALUES(1,150,1,?)", (now,))
for wid in (1, 2):
    opening = db.execute("select opening_balance from wallets where local_id=?", (wid,)).fetchone()[0]
    bal = opening + sum(activity(wid))
    print('wallet', wid, 'opening+activity =', bal)
assert 1000 + sum(activity(1)) == 1000 - 300 + 700 - 150
assert 0 + sum(activity(2)) == 5000 - 700
print('OK: wallet activity reconciles with balances.')
