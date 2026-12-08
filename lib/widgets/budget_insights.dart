import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../database/sqlite_database.dart';
import '../finance/budget_advisor.dart';
import '../models/budget.dart';
import '../services/app_data_service.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/formatters.dart';
import 'alkan_kit.dart';

/// Suggestions + 6-month history shown under the budget list. Everything is
/// derived from the user's own transactions (see [BudgetAdvisor]).
class BudgetInsights extends StatefulWidget {
  /// Called after a suggestion changed the budgets so the list can reload.
  final VoidCallback onChanged;
  const BudgetInsights({super.key, required this.onChanged});

  @override
  State<BudgetInsights> createState() => _BudgetInsightsState();
}

class _BudgetInsightsState extends State<BudgetInsights> {
  AppData? _d;
  List<BudgetTip> _tips = const [];
  List<MonthTotal> _history = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await AppDataService.load();
      final limits = {
        for (final b in d.budgets)
          if (b.category != null) b.category!: b.amount,
      };
      if (!mounted) return;
      setState(() {
        _d = d;
        _tips = BudgetAdvisor.advise(d.txns, limits, now: d.now);
        _history = BudgetAdvisor.history(d.txns, d.now);
      });
    } catch (_) {}
  }

  Future<void> _apply(BudgetTip t) async {
    final db = SQLiteDatabase();
    final now = DateTime.now();
    try {
      if (t.kind == BudgetTipKind.create) {
        await db.insertBudget(Budget(
          clientUuid: const Uuid().v4(),
          userId: '',
          category: t.category,
          amount: t.suggestedLimit,
          startDate: DateTime(now.year, now.month, 1),
          endDate: DateTime(now.year, now.month + 1, 0, 23, 59, 59),
          createdAt: now,
          updatedAt: now,
        ));
      } else {
        final existing = _d!.budgets.firstWhere((b) => b.category == t.category);
        await db.updateBudget(Budget(
          localId: existing.localId,
          serverId: existing.serverId,
          clientUuid: existing.clientUuid,
          userId: existing.userId,
          category: existing.category,
          amount: t.suggestedLimit,
          period: existing.period,
          startDate: existing.startDate,
          endDate: existing.endDate,
          syncStatus: 'pending',
          createdAt: existing.createdAt,
          updatedAt: now,
        ));
      }
      widget.onChanged();
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Could not update the budget. Please try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_d == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    const mn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final maxV = _history.fold<double>(1, (a, h) => h.expense > a ? h.expense : a);
    final cur = _history.isNotEmpty ? _history.last : null;
    final prev = _history.length > 1 ? _history[_history.length - 2] : null;
    String? compare;
    if (cur != null && prev != null && prev.expense > 0) {
      compare = 'Last month in full: ${Formatters.money(prev.expense)}. This month so far: ${Formatters.money(cur.expense)}.';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, AppSpacing.lg, AppSpacing.screenPadding, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_tips.isNotEmpty) ...[
          Text('Alkan\'s suggestions', style: AppTypography.h3.copyWith(color: scheme.onSurface)),
          const SizedBox(height: 4),
          Text('Based on your last few months. You decide.',
              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55))),
          const SizedBox(height: 10),
          for (final t in _tips)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AlkanCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    switch (t.kind) {
                      BudgetTipKind.create => 'Set a ${t.category} budget',
                      BudgetTipKind.raise => 'Raise ${t.category} budget',
                      BudgetTipKind.lower => 'Lower ${t.category} budget',
                    },
                    style: AppTypography.label.copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(height: 4),
                  Text(t.reason,
                      style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.7), height: 1.35)),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      onPressed: () => _apply(t),
                      child: Text('Use ${Formatters.money(t.suggestedLimit)}'),
                    ),
                  ),
                ]),
              ),
            ),
        ],
        if (_history.any((h) => h.expense > 0)) ...[
          const SizedBox(height: 8),
          Text('Last 6 months', style: AppTypography.h3.copyWith(color: scheme.onSurface)),
          const SizedBox(height: 10),
          AlkanCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                height: 120,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (var i = 0; i < _history.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Semantics(
                                label: '${mn[_history[i].month - 1]}: ${Formatters.money(_history[i].expense)}',
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween<double>(begin: 0, end: _history[i].expense / maxV),
                                  duration: Duration(milliseconds: 450 + i * 60),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, v, __) => FractionallySizedBox(
                                    heightFactor: v.clamp(0.03, 1.0),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: i == _history.length - 1
                                            ? scheme.primary
                                            : scheme.primary.withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(mn[_history[i].month - 1],
                              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55))),
                        ]),
                      ),
                    ),
                ]),
              ),
              if (compare != null) ...[
                const SizedBox(height: 10),
                Text(compare,
                    style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.65))),
              ],
            ]),
          ),
        ],
        const SizedBox(height: 8),
        Text('Estimates and suggestions use your own records only.',
            style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.45))),
      ]),
    );
  }
}
