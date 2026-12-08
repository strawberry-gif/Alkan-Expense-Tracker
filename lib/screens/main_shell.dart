import '../widgets/motion.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../alkan/alkan_brain.dart';
import '../alkan/alkan_reactor.dart';
import '../alkan/alkan_triggers.dart';
import '../services/app_refresh.dart';
import '../services/connectivity_service.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ios_kit.dart';
import '../widgets/sync_status_banner.dart';
import 'assistant/assistant_screen.dart';
import 'budget/budget_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'expenses/expense_list_screen.dart';
import 'more/more_screen.dart';

/// MainShell — the tabbed root that hosts the five primary screens.
///
/// Structure:
///   Column
///     ├─ SyncStatusBanner   (collapses to 0 height when idle)
///     └─ IndexedStack       (keeps visited tabs mounted so scroll
///                            position and form state survive tab
///                            switches)
///   bottomNavigationBar: custom _AlkanNavBar
///
/// Lazy loading: only the first tab is built at startup. Other tabs
/// are built the first time the user visits them, then kept alive.
/// This keeps the app's first frame fast even as more tabs are added.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  /// Tabs that have been visited at least once. Only these are
  /// built; unvisited tabs render as zero-size placeholders.
  final Set<int> _visited = {0};

  StreamSubscription<bool>? _net;

  @override
  void initState() {
    super.initState();
    AlkanBrain.instance.fire(AlkanEvent.appOpened);
    AlkanTriggers.refreshAmbient();
    _net = ConnectivityService.onChange.listen((online) {
      AlkanBrain.instance.fire(online ? AlkanEvent.backOnline : AlkanEvent.wentOffline);
    });
  }

  @override
  void dispose() {
    _net?.cancel();
    super.dispose();
  }

  static const _destinations = <_NavDestination>[
    _NavDestination(
      label: 'Home',
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard_rounded,
    ),
    _NavDestination(
      label: 'Expenses',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long_rounded,
    ),
    _NavDestination(
      label: 'Alkan',
      icon: Icons.auto_awesome_outlined,
      selectedIcon: Icons.auto_awesome_rounded,
    ),
    _NavDestination(
      label: 'Budget',
      icon: Icons.savings_outlined,
      selectedIcon: Icons.savings_rounded,
    ),
    _NavDestination(
      label: 'More',
      icon: Icons.grid_view_outlined,
      selectedIcon: Icons.grid_view_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Theme(
      data: IosKit.theme(context),
      child: Scaffold(
        backgroundColor: scheme.surface,
        body: Column(
          children: [
            const SizedBox(height: AppSpacing.xs),
            const SyncStatusBanner(),
            Expanded(
              child: TabFade(
                index: _index,
                child: IndexedStack(
                index: _index,
                // Hidden tabs stay mounted but must not animate (battery).
                children: List.generate(
                  5,
                  (i) => TickerMode(enabled: i == _index, child: _buildTab(i)),
                ),
              ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _AlkanNavBar(
          destinations: _destinations,
          selectedIndex: _index,
          onSelect: _onSelect,
        ),
      ),
    );
  }

  void _onSelect(int i) {
    AlkanBrain.instance.touch();
    final revisit = _visited.contains(i);
    setState(() {
      _index = i;
      _visited.add(i);
    });
    if (revisit && (i == 0 || i == 4)) AppRefresh.instance.bump();
  }

  Widget _buildTab(int i) {
    if (!_visited.contains(i)) return const SizedBox.shrink();
    switch (i) {
      case 0:
        return const DashboardScreen();
      case 1:
        return const ExpenseListScreen();
      case 2:
        return const AssistantScreen();
      case 3:
        return const BudgetScreen();
      case 4:
        return const MoreScreen();
      default:
        return const SizedBox.shrink();
    }
  }
}

class _NavDestination {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  const _NavDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}

class _AlkanNavBar extends StatelessWidget {
  final List<_NavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _AlkanNavBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkSurface : AppColors.lightSurface;

    return Container(
      margin: EdgeInsets.fromLTRB(
          12, 0, 12, MediaQuery.of(context).padding.bottom > 0 ? 0 : 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: const [
          BoxShadow(color: Color(0x1A10281D), blurRadius: 24, offset: Offset(0, 8)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 6,
          ),
          child: Row(
            children: [
              for (int i = 0; i < destinations.length; i++)
                Expanded(
                  child: _NavItem(
                    destination: destinations[i],
                    selected: i == selectedIndex,
                    // The assistant is the product's centre: always a filled pill.
                    featured: i == 2,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final _NavDestination destination;
  final bool selected;
  final bool featured;
  final VoidCallback onTap;

  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
    this.featured = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final primary = scheme.primary;
    final muted = scheme.onSurface.withValues(alpha: 0.55);

    return PressableOpacity(
      onTap: onTap,
      pressedOpacity: 0.6,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: featured
                    ? (selected ? primary : primary.withValues(alpha: 0.14))
                    : (selected ? primary.withValues(alpha: 0.12) : Colors.transparent),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: AnimatedScale(
                scale: selected ? 1.15 : 1,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutBack,
                child: Icon(
                  selected ? destination.selectedIcon : destination.icon,
                  size: 22,
                  color: featured
                      ? (selected ? scheme.onPrimary : primary)
                      : (selected ? primary : muted),
                ),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              style: TextStyle(
                fontFamily: IosKit.systemFont,
                fontSize: 11,
                letterSpacing: -0.1,
                color: selected ? primary : muted,
                fontWeight:
                    selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}