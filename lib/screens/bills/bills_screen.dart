import 'package:flutter/material.dart';

import '../../alkan/alkan_triggers.dart';
import '../../database/alkan_store.dart';
import '../../finance/finance_engine.dart';
import '../../finance/finance_models.dart';
import '../../services/app_data_service.dart';
import '../../services/category_store.dart';
import '../../models/alkan_models.dart';
import '../../models/expense.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/ios_kit.dart';
import '../../utils/formatters.dart';
import '../../widgets/alkan_kit.dart';

/// One scheduled occurrence of a recurring rule on a specific day.
class _Occurrence {
  final RecurringRule rule;
  final DateTime date;
  _Occurrence(this.rule, this.date);
}

class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key});

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _Suggestion {
  final RecurringCandidate candidate;
  final String category;
  const _Suggestion(this.candidate, this.category);
}

class _BillsScreenState extends State<BillsScreen> {
  final _store = AlkanStore.instance;
  List<_Suggestion> _suggestions = [];
  List<RecurringRule> _rules = [];
  List<Wallet> _wallets = [];
  bool _loading = true;
  bool _calendar = false;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await _store.recurring();
      final w = await _store.wallets();
      final sug = await _findSuggestions(r);
      if (!mounted) return;
      setState(() {
        _rules = r;
        _wallets = w;
        _suggestions = sug;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Repeating payments Alkan noticed in the history that aren't set up yet.
  /// Only recent ones (still repeating) are offered.
  Future<List<_Suggestion>> _findSuggestions(List<RecurringRule> existing) async {
    try {
      final data = await AppDataService.load();
      final names = existing.map((r) => r.title.toLowerCase().trim()).toSet();
      final now = DateTime.now();
      final out = <_Suggestion>[];
      for (final c in FinanceEngine.findRecurring(data.txns)) {
        if (names.contains(c.label.toLowerCase().trim())) continue;
        if (now.difference(c.lastSeen).inDays > c.averageGapDays * 2) continue; // stopped repeating
        final latest = data.expenses
            .where((e) => (e.merchant ?? '').trim().toLowerCase() == c.label.toLowerCase())
            .fold<Expense?>(null, (a, e) => a == null || e.expenseDate.isAfter(a.expenseDate) ? e : a);
        out.add(_Suggestion(c, latest?.category ?? 'Other'));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _adopt(_Suggestion s) async {
    final c = s.candidate;
    final freq = c.averageGapDays <= 10 ? Frequency.weekly : Frequency.monthly;
    var due = c.nextExpected;
    final today = _day(DateTime.now());
    var guard = 0;
    while (due.isBefore(today) && guard++ < 60) {
      due = Frequency.next(due, freq);
    }
    await _store.saveRecurring(RecurringRule(
      title: c.label,
      kind: 'expense',
      amount: c.typicalAmount,
      category: s.category,
      frequency: freq,
      nextDue: due,
      createdAt: DateTime.now(),
    ));
    await _load();
  }

  Widget _suggestionCard(ColorScheme scheme) {
    return AlkanCard(
      borderColor: scheme.primary.withValues(alpha: 0.3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Alkan noticed repeating payments',
            style: AppTypography.label.copyWith(color: scheme.onSurface)),
        const SizedBox(height: 2),
        Text('Add them so you get reminders. Only you decide.',
            style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
        const SizedBox(height: 8),
        for (final s in _suggestions)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.candidate.label, style: AppTypography.body.copyWith(color: scheme.onSurface)),
                  Text(
                      '${Formatters.money(s.candidate.typicalAmount)} · every ~${s.candidate.averageGapDays} days · seen ${s.candidate.occurrences}x',
                      style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                ]),
              ),
              OutlinedButton(onPressed: () => _adopt(s), child: const Text('Add')),
            ]),
          ),
      ]),
    );
  }

  DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Occurrences of active rules falling inside [month].
  List<_Occurrence> _occurrencesIn(DateTime month) {
    final end = DateTime(month.year, month.month + 1);
    final out = <_Occurrence>[];
    for (final r in _rules.where((r) => r.active)) {
      var d = r.nextDue;
      var guard = 0;
      while (d.isBefore(end) && guard++ < 80) {
        if (!d.isBefore(month)) out.add(_Occurrence(r, d));
        d = Frequency.next(d, r.frequency);
      }
    }
    out.sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  String _dueText(RecurringRule r) {
    final days = r.daysUntilDue(DateTime.now());
    if (days < 0) return '${-days} day${days == -1 ? '' : 's'} overdue';
    if (days == 0) return 'Due today';
    if (days == 1) return 'Due tomorrow';
    return 'Due in $days days · ${Formatters.shortDate(r.nextDue)}';
  }

  Future<void> _addOrEdit([RecurringRule? existing]) async {
    final title = TextEditingController(text: existing?.title ?? '');
    final amount = TextEditingController(text: existing == null ? '' : existing.amount.toStringAsFixed(2));
    var isIncome = existing?.isIncome ?? false;
    var category = existing?.category ?? 'Utilities';
    var freq = existing?.frequency ?? Frequency.monthly;
    var due = existing?.nextDue ?? DateTime.now().add(const Duration(days: 7));
    var reminder = existing?.reminderDays ?? 3;
    int? walletId = existing?.walletId;
    String? error;
    await showAlkanSheet<void>(
      context,
      title: existing == null ? 'New recurring item' : 'Edit recurring item',
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final scheme = Theme.of(ctx).colorScheme;
        final cats = isIncome ? CategoryStore.income : CategoryStore.expense;
        if (!cats.contains(category)) category = cats.first;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IosKit.chip(
                label: 'Bill / expense', selected: !isIncome, accent: scheme.primary, scheme: scheme,
                onTap: () => setS(() => isIncome = false)),
            const SizedBox(width: 8),
            IosKit.chip(
                label: 'Income', selected: isIncome, accent: scheme.primary, scheme: scheme,
                onTap: () => setS(() => isIncome = true)),
          ]),
          const SizedBox(height: AppSpacing.md),
          AlkanField(label: 'Name', controller: title, hint: 'Rent, Netflix, Salary…', autofocus: true),
          AlkanField(
              label: 'Amount',
              controller: amount,
              hint: '0.00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          IosKit.fieldLabel('Category', scheme),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in cats)
              IosKit.chip(
                  label: c, selected: category == c, accent: scheme.primary, scheme: scheme,
                  onTap: () => setS(() => category = c)),
          ]),
          const SizedBox(height: AppSpacing.md),
          IosKit.fieldLabel('Repeats', scheme),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final f in Frequency.all)
              IosKit.chip(
                  label: Frequency.label(f), selected: freq == f, accent: scheme.primary, scheme: scheme,
                  onTap: () => setS(() => freq = f)),
          ]),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_rounded),
            label: Text('Next due: ${Formatters.longDate(due)}'),
            onPressed: () async {
              final d = await showDatePicker(
                  context: ctx,
                  initialDate: due,
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now().add(const Duration(days: 3650)));
              if (d != null) setS(() => due = d);
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Row(children: [
            Expanded(child: Text('Remind me $reminder day${reminder == 1 ? '' : 's'} before')),
            IconButton(
                onPressed: reminder > 0 ? () => setS(() => reminder--) : null,
                icon: const Icon(Icons.remove_circle_outline_rounded)),
            IconButton(
                onPressed: reminder < 14 ? () => setS(() => reminder++) : null,
                icon: const Icon(Icons.add_circle_outline_rounded)),
          ]),
          if (_wallets.isNotEmpty)
            DropdownButtonFormField<int?>(
              initialValue: walletId,
              decoration: const InputDecoration(labelText: 'Wallet (optional)'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('None')),
                for (final w in _wallets) DropdownMenuItem<int?>(value: w.localId, child: Text(w.name)),
              ],
              onChanged: (v) => setS(() => walletId = v),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error!, style: TextStyle(color: scheme.error)),
            ),
          const SizedBox(height: AppSpacing.lg),
          IosPrimaryButton(
            label: existing == null ? 'Save' : 'Save changes',
            onTap: () async {
              final a = parseMoney(amount.text);
              if (title.text.trim().isEmpty) return setS(() => error = 'Give it a name.');
              if (a == null || a <= 0) return setS(() => error = 'Enter an amount greater than zero.');
              await _store.saveRecurring(RecurringRule(
                localId: existing?.localId,
                title: title.text.trim(),
                kind: isIncome ? 'income' : 'expense',
                amount: a,
                category: category,
                walletId: walletId,
                frequency: freq,
                nextDue: due,
                reminderDays: reminder,
                active: existing?.active ?? true,
                createdAt: existing?.createdAt ?? DateTime.now(),
              ));
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
          if (existing != null)
            TextButton.icon(
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete'),
              onPressed: () async {
                await _store.deleteRecurring(existing.localId!);
                if (ctx.mounted) Navigator.pop(ctx);
              },
            ),
        ]);
      }),
    );
    await _load();
  }

  Future<void> _markDone(RecurringRule r) async {
    try {
      await _store.markRecurringDone(r);
      if (r.isIncome) {
        AlkanTriggers.incomeSaved();
      } else {
        await AlkanTriggers.afterExpenseSaved(category: r.category);
      }
      if (mounted) IosKit.snack(context, r.isIncome ? 'Income recorded.' : 'Payment recorded.');
    } catch (_) {
      AlkanTriggers.problem();
      if (mounted) IosKit.snack(context, 'Could not record that. Please try again.', error: true);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlkanScaffold(
      title: 'Bills & calendar',
      subtitle: 'Know what\'s coming',
      actions: [
        IosIconButton(
          icon: _calendar ? Icons.view_list_rounded : Icons.calendar_month_rounded,
          onTap: () => setState(() => _calendar = !_calendar),
        ),
      ],
      floating: FloatingActionButton.extended(
        onPressed: () => _addOrEdit(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_rules.isEmpty && _suggestions.isEmpty)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Text(
                      'No recurring bills or income yet. Add rent, subscriptions or your salary and Alkan will remind you.',
                      textAlign: TextAlign.center,
                      style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.7)),
                    ),
                  ),
                )
              : (_calendar ? _calendarView(scheme) : _listView(scheme)),
    );
  }

  Widget _listView(ColorScheme scheme) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 110),
      children: [
        if (_suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _suggestionCard(scheme),
          ),
        for (var i = 0; i < _rules.length; i++)
          Reveal(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _ruleCard(_rules[i], scheme),
            ),
          ),
      ],
    );
  }

  Widget _ruleCard(RecurringRule r, ColorScheme scheme) {
    final days = r.daysUntilDue(DateTime.now());
    final color = !r.active
        ? scheme.onSurface.withValues(alpha: 0.4)
        : days < 0
            ? AppColors.error
            : days <= r.reminderDays
                ? AppColors.warning
                : scheme.primary;
    return AlkanCard(
      onTap: () => _addOrEdit(r),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.14),
            child: Icon(r.isIncome ? Icons.south_west_rounded : Icons.receipt_long_rounded, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.title, style: AppTypography.h3.copyWith(color: scheme.onSurface)),
              Text('${Frequency.label(r.frequency)} · ${r.active ? _dueText(r) : 'Paused'}',
                  style: AppTypography.caption.copyWith(color: color)),
            ]),
          ),
          Text(Formatters.money(r.amount), style: AppTypography.h3.copyWith(color: scheme.onSurface)),
        ]),
        if (r.active)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              OutlinedButton(onPressed: () => _markDone(r), child: Text(r.isIncome ? 'Received' : 'Mark paid')),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () async {
                  await _store.skipRecurring(r);
                  await _load();
                },
                child: const Text('Skip this one'),
              ),
              const Spacer(),
              Switch(
                value: r.active,
                onChanged: (v) async {
                  await _store.saveRecurring(r.copyWith(active: v));
                  await _load();
                },
              ),
            ]),
          )
        else
          Align(
            alignment: Alignment.centerRight,
            child: Switch(
              value: r.active,
              onChanged: (v) async {
                await _store.saveRecurring(r.copyWith(active: v));
                await _load();
              },
            ),
          ),
      ]),
    );
  }

  Widget _calendarView(ColorScheme scheme) {
    final occ = _occurrencesIn(_month);
    final byDay = <int, List<_Occurrence>>{};
    for (final o in occ) {
      (byDay[o.date.day] ??= []).add(o);
    }
    final first = DateTime(_month.year, _month.month);
    final lead = (first.weekday % 7); // Sunday-first grid
    final dim = DateTime(_month.year, _month.month + 1, 0).day;
    final totalDue = occ.where((o) => !o.rule.isIncome).fold<double>(0, (a, o) => a + o.rule.amount);
    final totalIn = occ.where((o) => o.rule.isIncome).fold<double>(0, (a, o) => a + o.rule.amount);
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    final today = _day(DateTime.now());
    final selDay = _selected != null && _selected!.year == _month.year && _selected!.month == _month.month
        ? _selected!.day
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 110),
      children: [
        Row(children: [
          IconButton(
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(
            child: Text('${months[_month.month - 1]} ${_month.year}',
                textAlign: TextAlign.center, style: AppTypography.h3.copyWith(color: scheme.onSurface)),
          ),
          IconButton(
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        AlkanCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(children: [
            Row(children: [
              for (final d in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(
                  child: Center(
                    child: Text(d, style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.5))),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            for (var row = 0; row < ((lead + dim) / 7).ceil(); row++)
              Row(children: [
                for (var col = 0; col < 7; col++)
                  Expanded(child: _cell(row * 7 + col - lead + 1, dim, byDay, today, selDay, scheme)),
              ]),
          ]),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(children: [
          Expanded(child: _stat('Bills due', Formatters.money(totalDue), AppColors.warning, scheme)),
          const SizedBox(width: 12),
          Expanded(child: _stat('Income expected', Formatters.money(totalIn), AppColors.success, scheme)),
        ]),
        SectionHeader(selDay == null ? 'This month' : '${months[_month.month - 1]} $selDay'),
        ...[
          for (final o in occ.where((o) => selDay == null || o.date.day == selDay))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AlkanCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  SizedBox(
                    width: 44,
                    child: Text('${o.date.day}', style: AppTypography.h3.copyWith(color: scheme.primary)),
                  ),
                  Expanded(child: Text(o.rule.title, style: AppTypography.body.copyWith(color: scheme.onSurface))),
                  Text((o.rule.isIncome ? '+' : '') + Formatters.money(o.rule.amount),
                      style: AppTypography.label.copyWith(
                          color: o.rule.isIncome ? AppColors.success : scheme.onSurface)),
                ]),
              ),
            ),
        ],
        if (occ.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text('Nothing scheduled this month.',
                textAlign: TextAlign.center,
                style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
          ),
      ],
    );
  }

  Widget _stat(String label, String value, Color c, ColorScheme scheme) => AlkanCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
          const SizedBox(height: 4),
          Text(value, style: AppTypography.h3.copyWith(color: c)),
        ]),
      );

  Widget _cell(int day, int dim, Map<int, List<_Occurrence>> byDay, DateTime today, int? sel, ColorScheme scheme) {
    if (day < 1 || day > dim) return const SizedBox(height: 44);
    final items = byDay[day] ?? const [];
    final isToday = today.year == _month.year && today.month == _month.month && today.day == day;
    final isSel = sel == day;
    return Semantics(
      button: true,
      label: '$day${items.isEmpty ? '' : ', ${items.length} scheduled'}',
      child: GestureDetector(
        onTap: () => setState(() => _selected = isSel ? null : DateTime(_month.year, _month.month, day)),
        child: Container(
          height: 44,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSel ? scheme.primary : (isToday ? scheme.primary.withValues(alpha: 0.12) : null),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('$day',
                style: AppTypography.label.copyWith(
                    color: isSel ? scheme.onPrimary : scheme.onSurface,
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w500)),
            const SizedBox(height: 2),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final o in items.take(3))
                Container(
                  width: 5,
                  height: 5,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSel ? scheme.onPrimary : (o.rule.isIncome ? AppColors.success : AppColors.warning),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}
