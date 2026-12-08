import '../models/expense.dart';
import '../models/income.dart';
import 'finance_models.dart';

/// Bridges the app's existing persistence models to the finance engine.
/// Soft-deleted rows (deletedAt != null) are skipped.
class FinanceAdapters {
  FinanceAdapters._();

  static List<FinanceTxn> fromRecords({
    required Iterable<Expense> expenses,
    required Iterable<Income> incomes,
  }) {
    final out = <FinanceTxn>[];
    for (final e in expenses) {
      if (e.deletedAt != null) continue;
      out.add(FinanceTxn(
        id: e.clientUuid,
        kind: TxnKind.expense,
        amount: e.amount,
        date: e.expenseDate,
        category: e.category,
        merchant: e.merchant,
        note: e.description,
      ));
    }
    for (final i in incomes) {
      if (i.deletedAt != null) continue;
      out.add(FinanceTxn(
        id: i.clientUuid,
        kind: TxnKind.income,
        amount: i.amount,
        date: i.incomeDate,
        category: i.source,
        note: i.description,
      ));
    }
    return out;
  }
}
