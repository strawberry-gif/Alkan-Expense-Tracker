import '../finance/finance_engine.dart';
import '../finance/finance_models.dart';
import 'assistant_intents.dart';
import 'assistant_models.dart';

String peso(double v) {
  final neg = v < 0;
  final fixed = v.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final buf = StringBuffer();
  final ip = parts[0];
  for (var i = 0; i < ip.length; i++) {
    if (i > 0 && (ip.length - i) % 3 == 0) buf.write(',');
    buf.write(ip[i]);
  }
  final dec = parts[1] == '00' ? '' : '.${parts[1]}';
  return '${neg ? '-' : ''}₱$buf$dec';
}

/// Answers finance questions from the user's real data. Every number comes
/// from [FinanceEngine] or direct sums; text is templated, never invented.
/// An optional language model may rephrase the result later, but must not
/// change figures.
class AssistantResponder {
  AssistantResponder._();

  static const suggestions = [
    'How much did I spend this week?',
    'What category is consuming most of my money?',
    'Can I afford to buy something worth ₱3,000?',
    'How much money can I save this month?',
    'What is my projected spending by the end of the month?',
    'Why did my expenses increase?',
    'What should I reduce next month?',
    'How much do I have left for this month?',
    'What are my upcoming bills?',
  ];

  static AssistantAnswer answer(
    String question,
    FinanceSnapshot s, {
    required DateTime now,
  }) {
    final intent = AssistantIntents.detect(question);
    final hasExpenses = s.txns.any((t) => t.kind == TxnKind.expense);
    final needsExpenses = {
      AssistantIntent.spentToday,
      AssistantIntent.spentThisWeek,
      AssistantIntent.spentThisMonth,
      AssistantIntent.topCategory,
      AssistantIntent.projection,
      AssistantIntent.whyIncrease,
      AssistantIntent.whatToReduce,
      AssistantIntent.unusual,
    }.contains(intent);
    if (needsExpenses && !hasExpenses) {
      return const AssistantAnswer(
        AssistantIntent.unknown,
        'I don\'t have any expenses to work with yet. Add a few and I can '
        'answer this properly.',
        followUps: ['What are my upcoming bills?'],
        needsData: true,
      );
    }

    switch (intent) {
      case AssistantIntent.spentToday:
        return _spent(s, now, 'today', DateTime(now.year, now.month, now.day),
            DateTime(now.year, now.month, now.day + 1));
      case AssistantIntent.spentThisWeek:
        final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
        return _spent(s, now, 'this week', monday,
            DateTime(monday.year, monday.month, monday.day + 7));
      case AssistantIntent.spentThisMonth:
        return _spent(s, now, 'this month', DateTime(now.year, now.month),
            DateTime(now.year, now.month + 1));
      case AssistantIntent.topCategory:
        return _top(s, now);
      case AssistantIntent.canAfford:
        return _afford(question, s, now);
      case AssistantIntent.canSave:
        return _save(s, now);
      case AssistantIntent.projection:
        return _projection(s, now);
      case AssistantIntent.whyIncrease:
        return _why(s, now);
      case AssistantIntent.whatToReduce:
        return _reduce(s, now);
      case AssistantIntent.leftThisMonth:
        return _left(s, now);
      case AssistantIntent.upcomingBills:
        return _bills(s, now);
      case AssistantIntent.balance:
        return _balance(s);
      case AssistantIntent.goals:
        return _goals(s);
      case AssistantIntent.debts:
        return _debts(s);
      case AssistantIntent.unusual:
        return _unusual(s, now);
      case AssistantIntent.help:
        return const AssistantAnswer(
          AssistantIntent.help,
          'Hi! I can look at your spending, budget, bills, goals and debts, '
          'and estimate where the month is heading. Try one of these.',
          followUps: [
            'How much did I spend this week?',
            'How much do I have left for this month?',
            'What are my upcoming bills?',
          ],
        );
      case AssistantIntent.unknown:
        return const AssistantAnswer(
          AssistantIntent.unknown,
          'I\'m not sure I understood that. I can answer questions about your '
          'spending, budget, savings, bills, goals and debts.',
          followUps: [
            'How much did I spend this week?',
            'What category is consuming most of my money?',
            'What are my upcoming bills?',
          ],
        );
    }
  }

  // ── intents ─────────────────────────────────────────────────────────────

  static AssistantAnswer _spent(FinanceSnapshot s, DateTime now, String label,
      DateTime from, DateTime to) {
    final sum = FinanceEngine.summarize(s.txns, from: from, toExclusive: to);
    final top = FinanceEngine.categoryBreakdown(s.txns, from: from, toExclusive: to);
    final b = StringBuffer();
    if (sum.expenseCount == 0) {
      b.write('You haven\'t logged any expenses $label.');
    } else {
      b.write('You spent ${peso(sum.expense)} $label across ${sum.expenseCount} '
          'expense${sum.expenseCount == 1 ? '' : 's'}.');
      if (top.isNotEmpty) {
        b.write(' Biggest category: ${top.first.category} '
            '(${peso(top.first.total)}, ${(top.first.share * 100).round()}%).');
      }
    }
    return AssistantAnswer(AssistantIntent.spentThisMonth, b.toString(),
        followUps: const [
          'What category is consuming most of my money?',
          'What is my projected spending by the end of the month?',
        ]);
  }

  static AssistantAnswer _top(FinanceSnapshot s, DateTime now) {
    final cats = FinanceEngine.categoryBreakdown(s.txns,
        from: DateTime(now.year, now.month),
        toExclusive: DateTime(now.year, now.month + 1));
    if (cats.isEmpty) {
      return const AssistantAnswer(AssistantIntent.topCategory,
          'No expenses logged this month yet, so there\'s no top category.');
    }
    final lines = cats
        .take(3)
        .map((c) => '${c.category}: ${peso(c.total)} (${(c.share * 100).round()}%)')
        .join('\n');
    return AssistantAnswer(
        AssistantIntent.topCategory,
        '${cats.first.category} is taking the biggest share of your spending this month.\n$lines',
        followUps: const ['What should I reduce next month?', 'Why did my expenses increase?']);
  }

  static AssistantAnswer _afford(String q, FinanceSnapshot s, DateTime now) {
    final price = AssistantIntents.extractAmount(q);
    if (price == null || price <= 0) {
      return const AssistantAnswer(AssistantIntent.canAfford,
          'Tell me the price, for example "Can I afford ₱3,000?", and I\'ll check it against your month.');
    }
    final f = FinanceEngine.forecastMonth(s.txns, now: now, budget: s.monthlyBudget);
    final r = FinanceEngine.canAfford(price, f, availableBalance: s.totalBalance);
    final head = switch (r.verdict) {
      AffordVerdict.yes => 'Yes, ${peso(price)} looks comfortable.',
      AffordVerdict.tight => '${peso(price)} is possible but tight.',
      AffordVerdict.no => '${peso(price)} would be a stretch right now.',
      AffordVerdict.unknown => 'I can\'t judge ${peso(price)} yet.',
    };
    return AssistantAnswer(AssistantIntent.canAfford, '$head ${r.explanation}',
        followUps: const ['How much do I have left for this month?']);
  }

  static AssistantAnswer _save(FinanceSnapshot s, DateTime now) {
    final month = FinanceEngine.summarizeMonth(s.txns, now.year, now.month);
    final f = FinanceEngine.forecastMonth(s.txns, now: now, budget: s.monthlyBudget);
    // Use this month's income; if none yet, the average of the last 3 months.
    double income = month.income;
    var basis = 'this month\'s income so far';
    if (income <= 0) {
      final prev = <double>[];
      for (var i = 1; i <= 3; i++) {
        final m = DateTime(now.year, now.month - i);
        final p = FinanceEngine.summarizeMonth(s.txns, m.year, m.month).income;
        if (p > 0) prev.add(p);
      }
      if (prev.isEmpty) {
        return const AssistantAnswer(AssistantIntent.canSave,
            'I need some income on record to estimate savings. Add your income and ask again.',
            needsData: true);
      }
      income = prev.reduce((a, b) => a + b) / prev.length;
      basis = 'your average income over recent months';
    }
    final est = income - f.projectedSpend;
    final text = est >= 0
        ? 'Based on $basis (${peso(income)}) and projected spending of ${peso(f.projectedSpend)}, you could save about ${peso(est)} this month. ${MonthForecast.disclaimer}'
        : 'At this pace you\'d spend about ${peso(-est)} more than $basis (${peso(income)}). Trimming a category or two could close that gap. ${MonthForecast.disclaimer}';
    return AssistantAnswer(AssistantIntent.canSave, text,
        followUps: const ['What should I reduce next month?']);
  }

  static AssistantAnswer _projection(FinanceSnapshot s, DateTime now) {
    final f = FinanceEngine.forecastMonth(s.txns, now: now, budget: s.monthlyBudget);
    final b = StringBuffer(
        'So far this month you\'ve spent ${peso(f.spentSoFar)} (about ${peso(f.dailyRate)} a day). '
        'If that pace continues, you\'ll end the month near ${peso(f.projectedSpend)}.');
    if (f.budget != null) {
      final left = f.projectedBudgetLeft!;
      b.write(left >= 0
          ? ' That would leave about ${peso(left)} of your ${peso(f.budget!)} budget.'
          : ' That would be about ${peso(-left)} over your ${peso(f.budget!)} budget.');
    }
    b.write(' ${MonthForecast.disclaimer}');
    if (f.confidence == ForecastConfidence.low) {
      b.write(' It\'s early in the month, so treat this loosely.');
    }
    return AssistantAnswer(AssistantIntent.projection, b.toString(),
        followUps: const ['What should I reduce next month?', 'How much money can I save this month?']);
  }

  static AssistantAnswer _why(FinanceSnapshot s, DateTime now) {
    final day = now.day;
    final curFrom = DateTime(now.year, now.month);
    final curTo = DateTime(now.year, now.month, day + 1);
    final prevFrom = DateTime(now.year, now.month - 1);
    final prevLast = DateTime(now.year, now.month, 0).day;
    final prevTo = DateTime(prevFrom.year, prevFrom.month, (day > prevLast ? prevLast : day) + 1);
    final cur = FinanceEngine.summarize(s.txns, from: curFrom, toExclusive: curTo).expense;
    final prev = FinanceEngine.summarize(s.txns, from: prevFrom, toExclusive: prevTo).expense;
    if (prev <= 0) {
      return const AssistantAnswer(AssistantIntent.whyIncrease,
          'I don\'t have last month\'s spending to compare against yet.');
    }
    final diff = cur - prev;
    final curCats = {for (final c in FinanceEngine.categoryBreakdown(s.txns, from: curFrom, toExclusive: curTo)) c.category: c.total};
    final prevCats = {for (final c in FinanceEngine.categoryBreakdown(s.txns, from: prevFrom, toExclusive: prevTo)) c.category: c.total};
    final deltas = <MapEntry<String, double>>[
      for (final k in {...curCats.keys, ...prevCats.keys})
        MapEntry(k, (curCats[k] ?? 0) - (prevCats[k] ?? 0)),
    ]..sort((a, b) => b.value.compareTo(a.value));
    final b = StringBuffer();
    if (diff <= 0) {
      b.write('Your spending isn\'t up. You\'re at ${peso(cur)} versus ${peso(prev)} by this day last month (${peso(-diff)} lower).');
    } else {
      b.write('Compared with the same point last month (${peso(prev)}), you\'re ${peso(diff)} higher at ${peso(cur)}.');
      final ups = deltas.where((e) => e.value > 0).take(2).toList();
      if (ups.isNotEmpty) {
        b.write(' Most of it comes from ${ups.map((e) => '${e.key} (+${peso(e.value)})').join(' and ')}.');
      }
    }
    return AssistantAnswer(AssistantIntent.whyIncrease, b.toString(),
        followUps: const ['What should I reduce next month?']);
  }

  static AssistantAnswer _reduce(FinanceSnapshot s, DateTime now) {
    final from = DateTime(now.year, now.month - 2);
    final to = DateTime(now.year, now.month + 1);
    final cats = FinanceEngine.categoryBreakdown(s.txns, from: from, toExclusive: to);
    if (cats.isEmpty) {
      return const AssistantAnswer(AssistantIntent.whatToReduce, 'Not enough spending history yet.');
    }
    final spikes = FinanceEngine.detectCategorySpikes(s.txns, now: now);
    final b = StringBuffer();
    final top = cats.take(2).toList();
    b.write('Your biggest areas over recent months are ${top.map((c) => '${c.category} (${peso(c.total / 3)} a month on average)').join(' and ')}. ');
    final target = top.first;
    final saving = target.total / 3 * 0.10;
    b.write('Trimming ${target.category} by 10% would free up about ${peso(saving)} a month.');
    if (spikes.isNotEmpty) {
      b.write(' ${spikes.first.reason}');
    }
    return AssistantAnswer(AssistantIntent.whatToReduce, b.toString(),
        followUps: const ['How much money can I save this month?']);
  }

  static AssistantAnswer _left(FinanceSnapshot s, DateTime now) {
    final spent = FinanceEngine.summarizeMonth(s.txns, now.year, now.month).expense;
    final f = FinanceEngine.forecastMonth(s.txns, now: now, budget: s.monthlyBudget);
    final daysLeft = f.daysRemaining + 1;
    if (s.monthlyBudget == null || s.monthlyBudget! <= 0) {
      return AssistantAnswer(AssistantIntent.leftThisMonth,
          'You\'ve spent ${peso(spent)} this month, but you haven\'t set a monthly budget, so I can\'t say how much is left. Set one in Budget and I\'ll track it.',
          needsData: true);
    }
    final left = s.monthlyBudget! - spent;
    final text = left >= 0
        ? 'You have ${peso(left)} left of your ${peso(s.monthlyBudget!)} budget with $daysLeft days to go, about ${peso(left / daysLeft)} a day.'
        : 'You\'re ${peso(-left)} over your ${peso(s.monthlyBudget!)} budget with $daysLeft days to go.';
    return AssistantAnswer(AssistantIntent.leftThisMonth, text,
        followUps: const ['What is my projected spending by the end of the month?']);
  }

  static AssistantAnswer _bills(FinanceSnapshot s, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final upcoming = s.bills
        .where((b) => !b.isIncome && !b.due.isBefore(today.subtract(const Duration(days: 30))))
        .toList()
      ..sort((a, b) => a.due.compareTo(b.due));
    if (upcoming.isEmpty) {
      return const AssistantAnswer(AssistantIntent.upcomingBills,
          'No bills are scheduled. Add recurring bills in Bills and I\'ll keep track.',
          needsData: true);
    }
    String when(DateTime d) {
      final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
      if (days < 0) return '${-days} day${days == -1 ? '' : 's'} overdue';
      if (days == 0) return 'due today';
      if (days == 1) return 'due tomorrow';
      return 'in $days days';
    }
    final next = upcoming.take(5).map((b) => '${b.title}: ${peso(b.amount)} (${when(b.due)})').join('\n');
    final in14 = upcoming
        .where((b) => b.due.isBefore(today.add(const Duration(days: 15))))
        .fold<double>(0, (a, b) => a + b.amount);
    return AssistantAnswer(AssistantIntent.upcomingBills,
        'Next up:\n$next\nAbout ${peso(in14)} is due in the next two weeks.',
        followUps: const ['How much do I have left for this month?']);
  }

  static AssistantAnswer _balance(FinanceSnapshot s) {
    if (s.totalBalance == null) {
      return const AssistantAnswer(AssistantIntent.balance, 'I can\'t read your balance right now.');
    }
    return AssistantAnswer(AssistantIntent.balance,
        'Your total balance across wallets is ${peso(s.totalBalance!)}. Transfers between your own wallets don\'t change it.',
        followUps: const ['How much do I have left for this month?']);
  }

  static AssistantAnswer _goals(FinanceSnapshot s) {
    if (s.goals.isEmpty) {
      return const AssistantAnswer(AssistantIntent.goals,
          'You don\'t have any savings goals yet. Create one in Goals to start tracking.',
          needsData: true);
    }
    final lines = s.goals.take(4).map((g) {
      final pct = g.target <= 0 ? 0 : (g.saved / g.target * 100).clamp(0, 100).round();
      return '${g.name}: ${peso(g.saved)} of ${peso(g.target)} ($pct%)';
    }).join('\n');
    return AssistantAnswer(AssistantIntent.goals, lines);
  }

  static AssistantAnswer _debts(FinanceSnapshot s) {
    final open = s.debts.where((d) => d.remaining > 0).toList();
    if (open.isEmpty) {
      return const AssistantAnswer(AssistantIntent.debts, 'You have no open debts on record.');
    }
    final total = open.fold<double>(0, (a, d) => a + d.remaining);
    final lines = open.take(4).map((d) => '${d.name}: ${peso(d.remaining)} left').join('\n');
    return AssistantAnswer(AssistantIntent.debts, 'You owe ${peso(total)} in total.\n$lines');
  }

  static AssistantAnswer _unusual(FinanceSnapshot s, DateTime now) {
    final large = FinanceEngine.detectLargeTransactions(s.txns,
        since: DateTime(now.year, now.month, now.day - 30));
    final spikes = FinanceEngine.detectCategorySpikes(s.txns, now: now);
    if (large.isEmpty && spikes.isEmpty) {
      return const AssistantAnswer(AssistantIntent.unusual,
          'Nothing stands out. Your recent spending looks in line with your usual pattern (or there isn\'t enough history to say otherwise).');
    }
    final lines = [...large.take(2).map((a) => a.reason), ...spikes.take(2).map((a) => a.reason)].join('\n');
    return AssistantAnswer(AssistantIntent.unusual, 'A couple of things are worth a look:\n$lines');
  }
}
