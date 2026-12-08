import 'package:flutter/material.dart';

import '../../alkan/alkan_brain.dart';
import '../../alkan/alkan_reactor.dart';
import '../../database/alkan_store.dart';
import '../../models/alkan_models.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/ios_kit.dart';
import '../../utils/formatters.dart';
import '../../widgets/alkan_kit.dart';

/// Debts are tracked on their own: paying one down is not new spending.
class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  final _store = AlkanStore.instance;
  List<Debt> _debts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await _store.debts();
      if (!mounted) return;
      setState(() {
        _debts = d;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final creditor = TextEditingController();
    final principal = TextEditingController();
    final monthly = TextEditingController();
    DateTime? due;
    String? error;
    await showAlkanSheet<void>(
      context,
      title: 'Add a debt',
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final scheme = Theme.of(ctx).colorScheme;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AlkanField(label: 'Name', controller: name, hint: 'Phone loan, Credit card…', autofocus: true),
          AlkanField(label: 'Owed to (optional)', controller: creditor),
          AlkanField(
              label: 'Amount owed',
              controller: principal,
              hint: '0.00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          AlkanField(
              label: 'Monthly payment (optional)',
              controller: monthly,
              hint: '0.00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_rounded),
            label: Text(due == null ? 'Due date (optional)' : Formatters.longDate(due!)),
            onPressed: () async {
              final d = await showDatePicker(
                  context: ctx,
                  initialDate: DateTime.now().add(const Duration(days: 30)),
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now().add(const Duration(days: 3650)));
              if (d != null) setS(() => due = d);
            },
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error!, style: TextStyle(color: scheme.error)),
            ),
          const SizedBox(height: AppSpacing.lg),
          IosPrimaryButton(
            label: 'Save debt',
            onTap: () async {
              final p = parseMoney(principal.text);
              final m = monthly.text.trim().isEmpty ? 0.0 : parseMoney(monthly.text);
              if (name.text.trim().isEmpty) return setS(() => error = 'Give it a name.');
              if (p == null || p <= 0) return setS(() => error = 'Enter the amount owed.');
              if (m == null || m < 0) return setS(() => error = 'Enter a valid monthly payment.');
              await _store.saveDebt(Debt(
                name: name.text.trim(),
                creditor: creditor.text.trim().isEmpty ? null : creditor.text.trim(),
                principal: p,
                monthlyPayment: m,
                dueDate: due,
                createdAt: DateTime.now(),
              ));
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ]);
      }),
    );
    await _load();
  }

  Future<void> _open(Debt d) async {
    final amount = TextEditingController(
        text: d.monthlyPayment > 0 && d.remaining > 0
            ? (d.monthlyPayment < d.remaining ? d.monthlyPayment : d.remaining).toStringAsFixed(2)
            : '');
    String? error;
    final history = await _store.debtPayments(d.localId!);
    if (!mounted) return;
    await showAlkanSheet<void>(
      context,
      title: d.name,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final scheme = Theme.of(ctx).colorScheme;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (d.creditor != null) Text('Owed to ${d.creditor}', style: AppTypography.caption),
          const SizedBox(height: 6),
          Text('${Formatters.money(d.remaining)} left of ${Formatters.money(d.principal)}',
              style: AppTypography.h3.copyWith(color: scheme.onSurface)),
          const SizedBox(height: 8),
          AlkanProgressBar(value: d.progress, color: scheme.primary, height: 10),
          const SizedBox(height: AppSpacing.lg),
          if (d.remaining > 0) ...[
            AlkanField(
                label: 'Record a payment',
                controller: amount,
                hint: '0.00',
                keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            if (error != null)
              Text(error!, style: TextStyle(color: scheme.error)),
            const SizedBox(height: AppSpacing.md),
            IosPrimaryButton(
              label: 'Record payment',
              onTap: () async {
                final a = parseMoney(amount.text);
                if (a == null || a <= 0) return setS(() => error = 'Enter an amount greater than zero.');
                final settled = await _store.payDebt(d.localId!, a);
                AlkanBrain.instance.fire(
                  settled ? AlkanEvent.goalReached : AlkanEvent.goalProgress,
                  detail: settled ? '${d.name} is fully paid. Great job!' : 'Payment recorded. One step closer.',
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
            ),
          ] else
            Text('Fully paid.', style: AppTypography.body.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
          if (history.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('Payments', style: AppTypography.h3.copyWith(color: scheme.onSurface)),
            for (final p in history.take(8))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(Formatters.money(p.amount)),
                trailing: Text(Formatters.shortDate(p.date)),
              ),
          ],
          TextButton.icon(
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete'),
            onPressed: () async {
              await _store.deleteDebt(d.localId!);
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ]);
      }),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final owed = _debts.where((d) => d.remaining > 0).fold<double>(0, (a, d) => a + d.remaining);
    return AlkanScaffold(
      title: 'Debts',
      subtitle: 'Track what you owe',
      floating: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Debt'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 110),
              children: [
                if (_debts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Text('No debts recorded. Nice. Add one if you want to track paying it off.',
                        textAlign: TextAlign.center,
                        style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.7))),
                  )
                else
                  AlkanCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Total owed', style: AppTypography.label.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                      const SizedBox(height: 4),
                      AnimatedMoney(owed, style: AppTypography.display.copyWith(color: scheme.onSurface)),
                    ]),
                  ),
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < _debts.length; i++)
                  Reveal(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: AlkanCard(
                        onTap: () => _open(_debts[i]),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(
                              child: Text(_debts[i].name,
                                  style: AppTypography.h3.copyWith(color: scheme.onSurface)),
                            ),
                            Text(Formatters.money(_debts[i].remaining),
                                style: AppTypography.h3.copyWith(color: scheme.onSurface)),
                          ]),
                          const SizedBox(height: 10),
                          AlkanProgressBar(value: _debts[i].progress, color: scheme.primary, height: 8),
                          const SizedBox(height: 6),
                          Text(
                              '${(_debts[i].progress * 100).round()}% paid'
                              '${_debts[i].dueDate == null ? '' : ' · due ${Formatters.shortDate(_debts[i].dueDate!)}'}',
                              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                        ]),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
