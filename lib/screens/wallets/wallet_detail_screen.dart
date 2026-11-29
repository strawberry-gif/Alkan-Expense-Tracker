import 'package:flutter/material.dart';

import '../../database/alkan_store.dart';
import '../../models/alkan_models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/formatters.dart';
import '../../widgets/alkan_kit.dart';

/// Everything that moved one wallet's balance: linked expenses and income,
/// transfers in/out and money set aside for goals.
class WalletDetailScreen extends StatefulWidget {
  final WalletWithBalance wallet;
  const WalletDetailScreen({super.key, required this.wallet});

  @override
  State<WalletDetailScreen> createState() => _WalletDetailScreenState();
}

class _WalletDetailScreenState extends State<WalletDetailScreen> {
  List<WalletEntry>? _entries;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final e = await AlkanStore.instance.walletActivity(widget.wallet.wallet.localId!);
      if (mounted) setState(() => _entries = e);
    } catch (_) {
      if (mounted) setState(() => _entries = const []);
    }
  }

  IconData _icon(WalletEntryKind k) => switch (k) {
        WalletEntryKind.expense => Icons.north_east_rounded,
        WalletEntryKind.income => Icons.south_west_rounded,
        WalletEntryKind.transferIn => Icons.call_received_rounded,
        WalletEntryKind.transferOut => Icons.call_made_rounded,
        WalletEntryKind.goal => Icons.flag_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final w = widget.wallet;
    final entries = _entries;
    return AlkanScaffold(
      title: w.wallet.name,
      subtitle: WalletType.label(w.wallet.type),
      body: entries == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 40),
                children: [
                  AlkanCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Balance', style: AppTypography.label.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                      const SizedBox(height: 4),
                      AnimatedMoney(w.balance, style: AppTypography.display.copyWith(color: scheme.onSurface)),
                      const SizedBox(height: 6),
                      Text('Started at ${Formatters.money(w.wallet.openingBalance)}',
                          style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                    ]),
                  ),
                  const SectionHeader('Activity'),
                  if (entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'Nothing yet. Pick this wallet when adding an expense or income, or transfer money to it.',
                        textAlign: TextAlign.center,
                        style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.65)),
                      ),
                    ),
                  for (var i = 0; i < entries.length; i++)
                    Reveal(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AlkanCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: (entries[i].amount >= 0 ? AppColors.success : scheme.primary)
                                  .withValues(alpha: 0.14),
                              child: Icon(_icon(entries[i].kind),
                                  size: 16, color: entries[i].amount >= 0 ? AppColors.success : scheme.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(entries[i].title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.label.copyWith(color: scheme.onSurface)),
                                Text(
                                    '${entries[i].subtitle == null ? '' : '${entries[i].subtitle} · '}${Formatters.shortDate(entries[i].date)}',
                                    style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                              ]),
                            ),
                            Text((entries[i].amount >= 0 ? '+' : '−') + Formatters.money(entries[i].amount.abs()),
                                style: AppTypography.label.copyWith(
                                    color: entries[i].amount >= 0 ? AppColors.success : scheme.onSurface)),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
