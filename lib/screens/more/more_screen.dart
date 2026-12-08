import 'package:flutter/material.dart';

import '../../alerts/alert_rules.dart';
import '../../services/app_data_service.dart';
import '../../services/app_refresh.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../widgets/alkan_kit.dart';
import '../alerts/alerts_screen.dart';
import '../analytics/analytics_screen.dart';
import '../bills/bills_screen.dart';
import '../categories/categories_screen.dart';
import '../debts/debts_screen.dart';
import '../goals/goals_screen.dart';
import '../income/income_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import '../wallets/wallets_screen.dart';

/// Hub for everything beyond the four main tabs.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  int _alertCount = 0;

  @override
  void initState() {
    super.initState();
    AppRefresh.instance.addListener(_loadBadge);
    _loadBadge();
  }

  @override
  void dispose() {
    AppRefresh.instance.removeListener(_loadBadge);
    super.dispose();
  }

  Future<void> _loadBadge() async {
    try {
      final d = await AppDataService.load();
      final n = d.alerts.where((a) => a.severity != AlertSeverity.positive).length;
      if (mounted) setState(() => _alertCount = n);
    } catch (_) {}
  }

  void _go(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    _loadBadge();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tiles = <(IconData, String, String, Widget, int)>[
      (Icons.account_balance_wallet_rounded, 'Income', 'Earnings and sources', const IncomeScreen(), 0),
      (Icons.insights_rounded, 'Analytics', 'Trends and breakdowns', const AnalyticsScreen(), 0),
      (Icons.account_balance_rounded, 'Wallets', 'Cash, GCash, banks', const WalletsScreen(), 0),
      (Icons.flag_rounded, 'Savings goals', 'Track what you\'re saving for', const GoalsScreen(), 0),
      (Icons.event_repeat_rounded, 'Bills & calendar', 'Recurring items and due dates', const BillsScreen(), 0),
      (Icons.handshake_rounded, 'Debts', 'Track and pay down what you owe', const DebtsScreen(), 0),
      (Icons.label_rounded, 'Categories', 'Add your own labels', const CategoriesScreen(), 0),
      (Icons.search_rounded, 'Search', 'Find any transaction', const SearchScreen(), 0),
      (Icons.notifications_rounded, 'Alerts', 'Budget, bills and goals', const AlertsScreen(), _alertCount),
      (Icons.settings_rounded, 'Settings', 'Appearance, data, account', const SettingsScreen(), 0),
    ];
    return AlkanScaffold(
      title: 'More',
      showBack: false,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 110),
        children: [
          for (var i = 0; i < tiles.length; i++)
            Reveal(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AlkanCard(
                  onTap: () => _go(tiles[i].$4),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(children: [
                    CircleAvatar(
                      backgroundColor: scheme.primary.withValues(alpha: 0.12),
                      child: Icon(tiles[i].$1, color: scheme.primary),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tiles[i].$2, style: AppTypography.h3.copyWith(color: scheme.onSurface)),
                        Text(tiles[i].$3,
                            style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                      ]),
                    ),
                    if (tiles[i].$5 > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: scheme.error, borderRadius: BorderRadius.circular(99)),
                        child: Text('${tiles[i].$5}',
                            style: TextStyle(color: scheme.onError, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
