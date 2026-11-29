/// Pure transaction search + filtering (no Flutter / DB imports).
library;

class SearchItem {
  final String id;
  final bool isIncome;
  final String title;
  final String category;
  final String? merchant;
  final String? note;
  final double amount;
  final DateTime date;
  final int? walletId;
  final String? walletName;

  const SearchItem({
    required this.id,
    required this.isIncome,
    required this.title,
    required this.category,
    this.merchant,
    this.note,
    required this.amount,
    required this.date,
    this.walletId,
    this.walletName,
  });
}

class SearchQuery {
  final String text;
  final bool? incomeOnly; // null = both, true = income, false = expenses
  final String? category;
  final DateTime? from; // inclusive (day)
  final DateTime? to; // inclusive (day)
  final int? walletId;
  final double? minAmount;
  final double? maxAmount;

  const SearchQuery({
    this.text = '',
    this.incomeOnly,
    this.category,
    this.from,
    this.to,
    this.walletId,
    this.minAmount,
    this.maxAmount,
  });

  bool get isEmpty =>
      text.trim().isEmpty &&
      incomeOnly == null &&
      category == null &&
      from == null &&
      to == null &&
      walletId == null &&
      minAmount == null &&
      maxAmount == null;
}

class SearchFilter {
  SearchFilter._();

  /// Every whitespace-separated word must match somewhere (title, category,
  /// merchant, note, wallet name or the amount), case-insensitively.
  static List<SearchItem> apply(Iterable<SearchItem> items, SearchQuery q) {
    final words = q.text
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final from = q.from == null ? null : DateTime(q.from!.year, q.from!.month, q.from!.day);
    final toEx = q.to == null ? null : DateTime(q.to!.year, q.to!.month, q.to!.day + 1);

    bool matches(SearchItem i) {
      if (q.incomeOnly != null && i.isIncome != q.incomeOnly) return false;
      if (q.category != null && i.category != q.category) return false;
      if (q.walletId != null && i.walletId != q.walletId) return false;
      if (from != null && i.date.isBefore(from)) return false;
      if (toEx != null && !i.date.isBefore(toEx)) return false;
      if (q.minAmount != null && i.amount < q.minAmount!) return false;
      if (q.maxAmount != null && i.amount > q.maxAmount!) return false;
      if (words.isEmpty) return true;
      final hay = [
        i.title,
        i.category,
        i.merchant ?? '',
        i.note ?? '',
        i.walletName ?? '',
        i.amount.toStringAsFixed(2),
        i.amount.round().toString(),
        i.isIncome ? 'income' : 'expense',
      ].join(' ').toLowerCase();
      return words.every(hay.contains);
    }

    final out = items.where(matches).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return out;
  }
}
