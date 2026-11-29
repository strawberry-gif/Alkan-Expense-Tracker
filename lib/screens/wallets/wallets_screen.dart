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
import 'wallet_detail_screen.dart';

class WalletsScreen extends StatefulWidget {
  const WalletsScreen({super.key});

  @override
  State<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends State<WalletsScreen> {
  final _store = AlkanStore.instance;
  List<WalletWithBalance> _wallets = [];
  double _total = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final w = await _store.walletsWithBalances();
      final t = await _store.totalBalance();
      if (!mounted) return;
      setState(() {
        _wallets = w;
        _total = t;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  IconData _icon(String t) => switch (t) {
        WalletType.cash => Icons.payments_rounded,
        WalletType.ewallet => Icons.phone_android_rounded,
        WalletType.bank => Icons.account_balance_rounded,
        WalletType.savings => Icons.savings_rounded,
        _ => Icons.account_balance_wallet_rounded,
      };

  Future<void> _addOrEdit([Wallet? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final opening = TextEditingController(
        text: existing == null ? '' : existing.openingBalance.toStringAsFixed(2));
    var type = existing?.type ?? WalletType.cash;
    String? error;
    await showAlkanSheet<void>(
      context,
      title: existing == null ? 'New wallet' : 'Edit wallet',
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final scheme = Theme.of(ctx).colorScheme;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AlkanField(label: 'Name', controller: name, hint: 'e.g. GCash', autofocus: true),
          IosKit.fieldLabel('Type', scheme),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in WalletType.all)
              IosKit.chip(
                label: WalletType.label(t),
                selected: type == t,
                accent: scheme.primary,
                scheme: scheme,
                onTap: () => setS(() => type = t),
              ),
          ]),
          const SizedBox(height: AppSpacing.md),
          AlkanField(
            label: 'Starting balance',
            controller: opening,
            hint: '0.00',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(error!, style: TextStyle(color: scheme.error)),
            ),
          IosPrimaryButton(
            label: existing == null ? 'Add wallet' : 'Save',
            onTap: () async {
              final n = name.text.trim();
              final o = opening.text.trim().isEmpty ? 0.0 : parseMoney(opening.text);
              if (n.isEmpty) return setS(() => error = 'Give the wallet a name.');
              if (o == null) return setS(() => error = 'Enter a valid starting balance.');
              final w = Wallet(
                localId: existing?.localId,
                name: n,
                type: type,
                openingBalance: o,
                archived: existing?.archived ?? false,
                createdAt: existing?.createdAt ?? DateTime.now(),
              );
              if (existing == null) {
                await _store.createWallet(w);
              } else {
                await _store.updateWallet(w);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ]);
      }),
    );
    await _load();
  }

  Future<void> _transfer() async {
    if (_wallets.length < 2) {
      IosKit.snack(context, 'Add at least two wallets to transfer between them.', error: true);
      return;
    }
    int from = _wallets.first.wallet.localId!;
    int to = _wallets[1].wallet.localId!;
    final amount = TextEditingController();
    final note = TextEditingController();
    String? error;
    final ok = await showAlkanSheet<bool>(
      context,
      title: 'Transfer between wallets',
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final scheme = Theme.of(ctx).colorScheme;
        DropdownButtonFormField<int> picker(String label, int value, ValueChanged<int> on) =>
            DropdownButtonFormField<int>(
              initialValue: value,
              decoration: InputDecoration(labelText: label),
              items: [
                for (final w in _wallets)
                  DropdownMenuItem(
                      value: w.wallet.localId, child: Text('${w.wallet.name} · ${Formatters.money(w.balance)}')),
              ],
              onChanged: (v) => v == null ? null : setS(() => on(v)),
            );
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          picker('From', from, (v) => from = v),
          const SizedBox(height: AppSpacing.md),
          picker('To', to, (v) => to = v),
          const SizedBox(height: AppSpacing.md),
          AlkanField(
              label: 'Amount',
              controller: amount,
              hint: '0.00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          AlkanField(label: 'Note (optional)', controller: note),
          Text('Transfers move your own money. They are never counted as income or spending.',
              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error!, style: TextStyle(color: scheme.error)),
            ),
          const SizedBox(height: AppSpacing.md),
          IosPrimaryButton(
            label: 'Transfer',
            onTap: () async {
              final a = parseMoney(amount.text);
              if (a == null || a <= 0) return setS(() => error = 'Enter an amount greater than zero.');
              try {
                await _store.transfer(
                    fromWalletId: from,
                    toWalletId: to,
                    amount: a,
                    note: note.text.trim().isEmpty ? null : note.text.trim());
                if (ctx.mounted) Navigator.pop(ctx, true);
              } on StoreException catch (e) {
                setS(() => error = e.message);
              }
            },
          ),
        ]);
      }),
    );
    if (ok == true) {
      AlkanBrain.instance.fire(AlkanEvent.transferDone);
      await _load();
    }
  }

  void _options(WalletWithBalance w) {
    showAlkanSheet<void>(context, title: w.wallet.name, builder: (ctx) {
      return Column(children: [
        ListTile(
          leading: const Icon(Icons.edit_rounded),
          title: const Text('Edit'),
          onTap: () {
            Navigator.pop(ctx);
            _addOrEdit(w.wallet);
          },
        ),
        ListTile(
          leading: const Icon(Icons.archive_rounded),
          title: const Text('Archive'),
          subtitle: const Text('Hidden from totals. Transactions are kept.'),
          onTap: () async {
            Navigator.pop(ctx);
            await _store.setWalletArchived(w.wallet.localId!, true);
            await _load();
          },
        ),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlkanScaffold(
      title: 'Wallets',
      subtitle: 'Cash, e-wallets and accounts',
      actions: [IosIconButton(icon: Icons.swap_horiz_rounded, onTap: _transfer)],
      floating: FloatingActionButton.extended(
        onPressed: () => _addOrEdit(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Wallet'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 110),
                children: [
                  AlkanCard(
                    gradient: LinearGradient(
                        colors: [scheme.primary, scheme.primary.withValues(alpha: 0.75)]),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Total balance',
                          style: AppTypography.label.copyWith(color: scheme.onPrimary.withValues(alpha: 0.8))),
                      const SizedBox(height: 6),
                      AnimatedMoney(_total,
                          style: AppTypography.display.copyWith(color: scheme.onPrimary)),
                    ]),
                  ),
                  if (_wallets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(
                        child: Text(
                          'No wallets yet. Add Cash, GCash, Maya or a bank account to see where your money is.',
                          textAlign: TextAlign.center,
                          style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.7)),
                        ),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  for (var i = 0; i < _wallets.length; i++)
                    Reveal(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: AlkanCard(
                          onTap: () async {
                            await Navigator.of(context).push(MaterialPageRoute<void>(
                                builder: (_) => WalletDetailScreen(wallet: _wallets[i])));
                            _load();
                          },
                          child: Row(children: [
                            CircleAvatar(
                              backgroundColor: scheme.primary.withValues(alpha: 0.12),
                              child: Icon(_icon(_wallets[i].wallet.type), color: scheme.primary),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(_wallets[i].wallet.name,
                                    style: AppTypography.h3.copyWith(color: scheme.onSurface)),
                                Text(WalletType.label(_wallets[i].wallet.type),
                                    style: AppTypography.caption
                                        .copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                              ]),
                            ),
                            Text(Formatters.money(_wallets[i].balance),
                                style: AppTypography.h3.copyWith(color: scheme.onSurface)),
                            IconButton(
                              tooltip: 'Wallet options',
                              icon: const Icon(Icons.more_vert_rounded),
                              onPressed: () => _options(_wallets[i]),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Expenses and income only count toward a wallet when you pick it while adding them.',
                      style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
