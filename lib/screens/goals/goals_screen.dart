import 'package:flutter/material.dart';

import '../../alkan/alkan_companion.dart';
import '../../alkan/alkan_reactor.dart';
import '../../alkan/alkan_triggers.dart';
import '../../database/alkan_store.dart';
import '../../models/alkan_models.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/ios_kit.dart';
import '../../utils/formatters.dart';
import '../../widgets/alkan_kit.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  final _store = AlkanStore.instance;
  List<SavingsGoal> _goals = [];
  List<Wallet> _wallets = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await _store.goals();
      final w = await _store.wallets();
      if (!mounted) return;
      setState(() {
        _goals = g;
        _wallets = w;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final target = TextEditingController();
    DateTime? deadline;
    String? error;
    await showAlkanSheet<void>(
      context,
      title: 'New savings goal',
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final scheme = Theme.of(ctx).colorScheme;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AlkanField(label: 'Goal', controller: name, hint: 'Laptop, Emergency fund, Trip…', autofocus: true),
          AlkanField(
              label: 'Target amount',
              controller: target,
              hint: '0.00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_rounded),
            label: Text(deadline == null ? 'Add a deadline (optional)' : Formatters.longDate(deadline!)),
            onPressed: () async {
              final d = await showDatePicker(
                context: ctx,
                initialDate: DateTime.now().add(const Duration(days: 90)),
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 3650)),
              );
              if (d != null) setS(() => deadline = d);
            },
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error!, style: TextStyle(color: scheme.error)),
            ),
          const SizedBox(height: AppSpacing.lg),
          IosPrimaryButton(
            label: 'Create goal',
            onTap: () async {
              final t = parseMoney(target.text);
              if (name.text.trim().isEmpty) return setS(() => error = 'Name your goal.');
              if (t == null || t <= 0) return setS(() => error = 'Enter a target greater than zero.');
              await _store.createGoal(SavingsGoal(
                  name: name.text.trim(), target: t, deadline: deadline, createdAt: DateTime.now()));
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ]);
      }),
    );
    await _load();
  }

  Future<void> _open(SavingsGoal g) async {
    final amount = TextEditingController();
    int? walletId;
    String? error;
    final history = await _store.contributions(g.localId!);
    if (!mounted) return;
    await showAlkanSheet<void>(
      context,
      title: g.name,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final scheme = Theme.of(ctx).colorScheme;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${Formatters.money(g.saved)} of ${Formatters.money(g.target)}',
              style: AppTypography.h3.copyWith(color: scheme.onSurface)),
          const SizedBox(height: 8),
          AlkanProgressBar(value: g.progress, color: scheme.primary, height: 10),
          const SizedBox(height: AppSpacing.lg),
          if (!g.reached) ...[
            AlkanField(
                label: 'Add savings',
                controller: amount,
                hint: '0.00',
                keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            if (_wallets.isNotEmpty)
              DropdownButtonFormField<int?>(
                initialValue: walletId,
                decoration: const InputDecoration(labelText: 'Take from wallet (optional)'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Don\'t track a wallet')),
                  for (final w in _wallets) DropdownMenuItem<int?>(value: w.localId, child: Text(w.name)),
                ],
                onChanged: (v) => setS(() => walletId = v),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!, style: TextStyle(color: scheme.error)),
              ),
            const SizedBox(height: AppSpacing.md),
            IosPrimaryButton(
              label: 'Add to goal',
              onTap: () async {
                final a = parseMoney(amount.text);
                if (a == null || a <= 0) return setS(() => error = 'Enter an amount greater than zero.');
                final r = await _store.contribute(goalId: g.localId!, amount: a, walletId: walletId);
                AlkanTriggers.goalContributed(
                    saved: r.saved, target: g.target, reached: r.justReached, name: g.name);
                if (ctx.mounted) Navigator.pop(ctx);
                if (r.justReached && mounted) _celebrate(g);
              },
            ),
          ] else
            Text('Goal reached. Well done!',
                style: AppTypography.body.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
          if (history.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('History', style: AppTypography.h3.copyWith(color: scheme.onSurface)),
            for (final h in history.take(8))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(Formatters.money(h.amount)),
                trailing: Text(Formatters.shortDate(h.date)),
              ),
          ],
          TextButton.icon(
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete goal'),
            onPressed: () async {
              await _store.deleteGoal(g.localId!);
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ]);
      }),
    );
    await _load();
  }

  void _celebrate(SavingsGoal g) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const AlkanCompanion(size: 190, mood: AlkanMood.celebrating, showBubble: false),
            Text('Goal reached!', style: AppTypography.h2),
            const SizedBox(height: 6),
            Text('You saved ${Formatters.money(g.target)} for ${g.name}.',
                textAlign: TextAlign.center, style: AppTypography.body),
            const SizedBox(height: AppSpacing.lg),
            IosPrimaryButton(label: 'Yay', onTap: () => Navigator.pop(ctx)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlkanScaffold(
      title: 'Savings goals',
      subtitle: 'Small steps add up',
      floating: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Goal'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _goals.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const AlkanCompanion(size: 170, mood: AlkanMood.encouraging, showBubble: false),
                      Text('Start with one goal',
                          style: AppTypography.h2.copyWith(color: scheme.onSurface)),
                      const SizedBox(height: 6),
                      Text('An emergency fund, a new phone, a trip. Pick something and add to it as you can.',
                          textAlign: TextAlign.center,
                          style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.7))),
                    ]),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 110),
                  children: [
                    for (var i = 0; i < _goals.length; i++)
                      Reveal(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: AlkanCard(
                            onTap: () => _open(_goals[i]),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(
                                  child: Text(_goals[i].name,
                                      style: AppTypography.h3.copyWith(color: scheme.onSurface)),
                                ),
                                if (_goals[i].reached)
                                  Icon(Icons.check_circle_rounded, color: scheme.primary),
                              ]),
                              const SizedBox(height: 10),
                              AlkanProgressBar(value: _goals[i].progress, color: scheme.primary, height: 10),
                              const SizedBox(height: 8),
                              Text(
                                  '${Formatters.money(_goals[i].saved)} of ${Formatters.money(_goals[i].target)}'
                                  '${_goals[i].deadline == null ? '' : ' · by ${Formatters.shortDate(_goals[i].deadline!)}'}',
                                  style: AppTypography.caption
                                      .copyWith(color: scheme.onSurface.withValues(alpha: 0.65))),
                            ]),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
