import 'package:flutter/material.dart';

import '../../finance/finance_engine.dart';
import '../../services/app_data_service.dart';
import '../../utils/formatters.dart';
import '../../widgets/alkan_kit.dart';

class SummaryRingCard extends StatefulWidget {
  final AppData data;
  const SummaryRingCard({super.key, required this.data});

  @override
  State<SummaryRingCard> createState() => _SummaryRingCardState();
}

class _SummaryRingCardState extends State<SummaryRingCard> {
  int _range = 1;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final scheme = Theme.of(context).colorScheme;
    final today = DateTime(d.now.year, d.now.month, d.now.day);
    final from = switch (_range) {
      0 => today,
      1 => DateTime(today.year, today.month, today.day - 6),
      _ => DateTime(today.year, today.month),
    };
    final sum = FinanceEngine.summarize(d.txns,
        from: from,
        toExclusive: DateTime(today.year, today.month, today.day + 1));
    final budget = d.monthlyBudget;
    final used = budget == null ? 0.0 : d.month.expense / budget;
    return AlkanCard(
      child: Row(children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: used),
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => SizedBox.square(
            dimension: 96,
            child: Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(
                value: v.clamp(0.0, 1.0),
                strokeWidth: 9,
                color: used >= 1 ? scheme.error : scheme.primary,
              ),
              Center(
                  child: Text(budget == null
                      ? 'No budget'
                      : '${(v * 100).round()}%\nused',
                      textAlign: TextAlign.center)),
            ]),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedMoney(sum.income, style: TextStyle(color: scheme.primary, fontSize: 18)),
            AnimatedMoney(sum.expense, style: TextStyle(color: scheme.error, fontSize: 18)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final (i, label) in ['Day', 'Week', 'Month'].indexed)
                ChoiceChip(
                  label: Text(label),
                  selected: _range == i,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _range = i),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}
