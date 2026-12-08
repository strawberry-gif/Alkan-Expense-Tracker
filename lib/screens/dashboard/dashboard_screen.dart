
import 'summary_ring_card.dart';
import 'package:flutter/material.dart';

import '../../alkan/alkan_brain.dart';
import '../../alkan/alkan_companion.dart';
import '../../alkan/alkan_reactor.dart';
import '../../alkan/alkan_triggers.dart';
import '../../alerts/alert_rules.dart';
import '../../database/sqlite_database.dart';
import '../../finance/finance_engine.dart';
import '../../finance/finance_models.dart';
import '../../models/ai_insight.dart';
import '../../models/expense.dart';
import '../../models/user.dart';
import '../../services/ai_service.dart';
import '../../services/app_data_service.dart';
import '../../services/app_refresh.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/ios_kit.dart';
import '../../utils/formatters.dart';
import '../../widgets/alkan_kit.dart';
import '../alerts/alerts_screen.dart';
import '../assistant/assistant_screen.dart';
import '../bills/bills_screen.dart';
import '../expenses/add_expense_screen.dart';
import '../expenses/ai_input_screen.dart';
import '../expenses/expense_detail_screen.dart';
import '../goals/goals_screen.dart';
import '../income/add_income_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';

/// Home. Everything shown is computed from the user's stored data by
/// [AppDataService] / [FinanceEngine]; nothing is placeholder content.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _LocalInsight {
  final String title;
  final String message;
  final AlertSeverity severity;
  const _LocalInsight(this.title, this.message, this.severity);
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _db = SQLiteDatabase();

  bool _loading = true;
  String? _userName;
  AppData? _d;
  AiInsight? _cloudInsight;
  bool _refreshingInsight = false;
  DateTime? _lastInsightRefresh;

  @override
  void initState() {
    super.initState();
    AppRefresh.instance.addListener(_onRefresh);
    _loadAll();
  }

  void _onRefresh() {
    if (mounted && !_loading) _loadAll();
  }

  @override
  void dispose() {
    AppRefresh.instance.removeListener(_onRefresh);
    super.dispose();
  }

  Future<void> _loadAll() async {
    AppData? data;
    try {
      data = await AppDataService.load();
    } catch (_) {
      data = null;
    }
    User? user;
    AiInsight? insight;
    try {
      user = await AuthService.getStoredUser();
    } catch (_) {}
    try {
      insight = await _db.getLatestAiInsight();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _d = data;
      _userName = user?.name;
      _cloudInsight = insight;
      _loading = false;
    });
    if (data != null) {
      AlkanBrain.instance.fire(AlkanEvent.dashboardEntered);
      AlkanTriggers.refreshAmbient(data);
      if (!data.hasAnyTransactions) AlkanBrain.instance.fire(AlkanEvent.emptyState);
      _refreshCloudInsight(silent: true);
    }
  }

  /// Optional cloud insight. Failure (offline, no server, no key) is silent:
  /// the local insight above always works.
  Future<void> _refreshCloudInsight({bool silent = false}) async {
    if (_refreshingInsight) return;
    final now = DateTime.now();
    if (silent &&
        _lastInsightRefresh != null &&
        now.difference(_lastInsightRefresh!) < const Duration(minutes: 5)) {
      return;
    }
    if (mounted) setState(() => _refreshingInsight = true);
    try {
      final user = await AuthService.getStoredUser();
      final fresh = await AIService.fetchInsight(userId: user?.id.toString() ?? 'local_user');
      if (fresh == null) {
        if (!silent && mounted) IosKit.snack(context, 'Cloud insight unavailable. Local insight is still on.');
        return;
      }
      await _db.insertAiInsight(fresh);
      await _db.pruneAiInsights(keep: 20);
      _lastInsightRefresh = now;
      if (mounted) setState(() => _cloudInsight = fresh);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _refreshingInsight = false);
    }
  }

  Future<void> _push(Widget screen) async {
    await Navigator.push(context, IosKit.route(screen));
    if (mounted) _loadAll();
  }

  Future<void> _openExpense(Expense e) async {
    final changed = await Navigator.push<bool>(
        context, IosKit.route(ExpenseDetailScreen(localId: e.localId!)));
    if (changed == true) _loadAll();
  }

  // ── local insight (explainable, from FinanceEngine) ─────────────────────

  _LocalInsight _insight(AppData d) {
    if (!d.hasAnyTransactions) {
      return const _LocalInsight('Let\'s get started',
          'Add your first expense or income and I\'ll start spotting patterns for you.', AlertSeverity.info);
    }
    final f = d.forecast;
    switch (f.outlook) {
      case BudgetOutlook.over:
        return _LocalInsight('You\'re over budget',
            'Spent ${Formatters.money(f.spentSoFar)} of ${Formatters.money(f.budget!)}. A few small cuts can still soften the rest of the month.',
            AlertSeverity.critical);
      case BudgetOutlook.likelyOver:
        return _LocalInsight('You may go over budget',
            'At this pace you\'ll spend about ${Formatters.money(f.projectedSpend)} (estimate) against ${Formatters.money(f.budget!)}.',
            AlertSeverity.warning);
      case BudgetOutlook.watch:
        return _LocalInsight('Keep an eye on your budget',
            '${Formatters.money(f.budget! - f.spentSoFar)} left for ${f.daysRemaining + 1} days.', AlertSeverity.warning);
      default:
        break;
    }
    final bill = d.upcomingBills(limit: 1);
    if (bill.isNotEmpty && bill.first.daysUntilDue(d.now) <= bill.first.reminderDays) {
      final b = bill.first;
      final days = b.daysUntilDue(d.now);
      return _LocalInsight('${b.title} ${days < 0 ? 'is overdue' : days == 0 ? 'is due today' : 'is due soon'}',
          '${Formatters.money(b.amount)} ${days > 0 ? 'in $days day${days == 1 ? '' : 's'}' : ''}'.trim(),
          days < 0 ? AlertSeverity.critical : AlertSeverity.warning);
    }
    final large = FinanceEngine.detectLargeTransactions(d.txns, since: d.now.subtract(const Duration(days: 7)));
    if (large.isNotEmpty) {
      return _LocalInsight('One expense stood out', large.first.reason, AlertSeverity.info);
    }
    final rate = d.month.savingsRate;
    if (rate != null && rate >= 0.2) {
      return _LocalInsight('You\'re saving well',
          'You\'ve kept ${(rate * 100).round()}% of this month\'s income so far.', AlertSeverity.positive);
    }
    if (d.forecast.outlook == BudgetOutlook.onTrack) {
      return _LocalInsight('On track',
          'Projected spending is about ${Formatters.money(f.projectedSpend)} (estimate), inside your budget.', AlertSeverity.positive);
    }
    return _LocalInsight('Steady so far',
        'You\'ve spent ${Formatters.money(d.month.expense)} this month. Set a budget to get a forecast.', AlertSeverity.info);
  }

  Color _sev(AlertSeverity s, ColorScheme scheme) => switch (s) {
        AlertSeverity.critical => scheme.danger,
        AlertSeverity.warning => scheme.warn,
        AlertSeverity.positive => scheme.ok,
        AlertSeverity.info => scheme.primary,
      };

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: alkanPage(context),
      body: Theme(
        data: IosKit.theme(context),
        child: Stack(children: [
          IosKit.ambientBackground(scheme),
          SafeArea(
            bottom: false,
            child: _loading
                ? const _DashboardSkeleton()
                : RefreshIndicator(
                    onRefresh: _loadAll,
                    color: scheme.primary,
                    child: _d == null ? _errorView(scheme) : _content(_d!, scheme),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _errorView(ColorScheme scheme) => ListView(
        padding: const EdgeInsets.all(AppSpacing.screenPadding),
        children: [
          const SizedBox(height: 60),
          const Center(child: AlkanCompanion(size: 170, mood: AlkanMood.error, showBubble: false)),
          Text('Couldn\'t load your data',
              textAlign: TextAlign.center, style: AppTypography.h2.copyWith(color: scheme.onSurface)),
          const SizedBox(height: 6),
          Text('Pull down or tap retry. Your data on this phone is safe.',
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.65))),
          const SizedBox(height: AppSpacing.lg),
          IosPrimaryButton(label: 'Retry', onTap: _loadAll),
        ],
      );

  Widget _content(AppData d, ColorScheme scheme) {
    final insight = _insight(d);
    final sections = <Widget>[
      _header(d, scheme),
      const SizedBox(height: AppSpacing.lg),
      _alkanCard(d, insight, scheme),
      const SizedBox(height: AppSpacing.md),
      _quickActions(scheme),
      const SizedBox(height: AppSpacing.md),
      SummaryRingCard(data: d),
      if (d.upcomingBills().isNotEmpty) ...[
        SectionHeader('Payments due', action: 'See all', onAction: () => _push(const BillsScreen())),
        _billsCard(d, scheme),
      ],
      const SectionHeader('Recent transactions'),
      _recentCard(d, scheme),
      const SizedBox(height: AppSpacing.md),
      _hero(d, scheme),
      if (d.monthlyBudget != null) ...[
        const SizedBox(height: AppSpacing.md),
        _budgetCard(d, scheme),
      ],
      const SectionHeader('Last 7 days'),
      _weekCard(d, scheme),
      const SectionHeader('This month'),
      _flowCard(d, scheme),
      if (d.categories.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.md),
        _categoryCard(d, scheme),
      ],
      if (d.goals.isNotEmpty) ...[
        SectionHeader('Savings goals', action: 'See all', onAction: () => _push(const GoalsScreen())),
        _goalsCard(d, scheme),
      ],
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding, AppSpacing.lg, AppSpacing.screenPadding, 120),
      children: [
        for (var i = 0; i < sections.length; i++) Reveal(index: i < 6 ? i : 0, child: sections[i]),
      ],
    );
  }

  // ── sections ────────────────────────────────────────────────────────────

  Widget _header(AppData d, ColorScheme scheme) {
    final first = _userName?.split(' ').first ?? 'Welcome back';
    final alertCount = d.alerts.where((a) => a.severity != AlertSeverity.positive).length;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final now = d.now;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${_greeting()} · ${days[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}'.toUpperCase(),
              style: IosKit.kicker(scheme)),
          const SizedBox(height: 2),
          Text(first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.h1.copyWith(color: scheme.onSurface)),
        ]),
      ),
      IosIconButton(icon: Icons.search_rounded, onTap: () => _push(const SearchScreen())),
      const SizedBox(width: 8),
      Stack(clipBehavior: Clip.none, children: [
        IosIconButton(icon: Icons.notifications_none_rounded, onTap: () => _push(const AlertsScreen())),
        if (alertCount > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: scheme.error, borderRadius: BorderRadius.circular(99)),
              child: Text('$alertCount', style: TextStyle(color: scheme.onError, fontSize: 10, fontWeight: FontWeight.w800)),
            ),
          ),
      ]),
      const SizedBox(width: 8),
      IosIconButton(icon: Icons.settings_outlined, onTap: () => _push(const SettingsScreen())),
    ]);
  }

  Widget _hero(AppData d, ColorScheme scheme) {
    final m = d.month;
    final net = m.net;
    Widget stat(String label, double v, Color c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(),
                style: AppTypography.microLabel
                    .copyWith(color: scheme.onSurface.withValues(alpha: 0.55), letterSpacing: 0.9)),
            const SizedBox(height: 4),
            AnimatedMoney(v, compact: true, style: AppTypography.numericMedium.copyWith(color: c)),
          ]),
        );
    final divider = Container(
        width: 1, height: 34, margin: const EdgeInsets.symmetric(horizontal: 14),
        color: scheme.outlineVariant);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TOTAL BALANCE', style: IosKit.kicker(scheme)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedMoney(d.totalBalance,
                  style: AppTypography.hero.copyWith(color: scheme.onSurface)),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Icon(net >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                  size: 16, color: net >= 0 ? scheme.ok : scheme.danger),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${net >= 0 ? '+' : '−'}${Formatters.money(net.abs())} this month',
                  style: AppTypography.caption.copyWith(
                      color: net >= 0 ? scheme.ok : scheme.danger, fontWeight: FontWeight.w700),
                ),
              ),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        AlkanCompanion(size: 150, onTap: () => _push(const AssistantScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      const AlkanHairline(),
      const SizedBox(height: AppSpacing.md),
      Row(children: [
        stat('Income', m.income, scheme.ok),
        divider,
        stat('Spent', m.expense, scheme.onSurface),
        divider,
        stat('Saved', d.totalSaved, scheme.primary),
      ]),
    ]);
  }


  Widget _quickActions(ColorScheme scheme) {
    Widget a(IconData i, String l, VoidCallback t) => Expanded(
          child: PressableOpacity(
            onTap: t,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Column(children: [
                Icon(i, color: scheme.primary),
                const SizedBox(height: 4),
                Text(l, style: AppTypography.caption.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        );
    return Row(children: [
      a(Icons.remove_circle_outline_rounded, 'Expense', () => _push(const AddExpenseScreen())),
      const SizedBox(width: 10),
      a(Icons.add_circle_outline_rounded, 'Income', () => _push(const AddIncomeScreen())),
      const SizedBox(width: 10),
      a(Icons.bolt_rounded, 'Quick add', () => _push(const AIInputScreen())),
      const SizedBox(width: 10),
      a(Icons.auto_awesome_rounded, 'Ask Alkan', () => _push(const AssistantScreen())),
    ]);
  }

  Widget _alkanCard(AppData d, _LocalInsight ins, ColorScheme scheme) {
    final accent = _sev(ins.severity, scheme);
    final cloud = _cloudInsight;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: alkanIsDark(context) ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('ALKAN SAYS', style: IosKit.kicker(scheme, color: accent)),
          const Spacer(),
          Text('calculated on your phone',
              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.5), fontSize: 11)),
        ]),
        const SizedBox(height: 6),
        Text(ins.title, style: AppTypography.h3.copyWith(color: scheme.onSurface)),
        const SizedBox(height: 4),
        Text(ins.message,
            style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.8), height: 1.4)),
        const SizedBox(height: 10),
        PressableOpacity(
          onTap: () => _push(const AssistantScreen()),
          child: Text('Ask Alkan anything →', style: AppTypography.label.copyWith(color: accent)),
        ),
        if (cloud != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: Text('Cloud insight: ${cloud.title}',
                  style: AppTypography.label.copyWith(color: scheme.onSurface.withValues(alpha: 0.8))),
            ),
            if (_refreshingInsight)
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8))
            else
              PressableOpacity(
                onTap: () => _refreshCloudInsight(),
                child: Icon(Icons.refresh_rounded, size: 18, color: scheme.onSurface.withValues(alpha: 0.5)),
              ),
          ]),
          const SizedBox(height: 2),
          Text(cloud.message,
              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.65), height: 1.35)),
        ],
      ]),
    );
  }


  Widget _budgetCard(AppData d, ColorScheme scheme) {
    final f = d.forecast;
    final b = d.monthlyBudget!;
    final used = (f.spentSoFar / b);
    final color = used > 1
        ? scheme.danger
        : used >= 0.8
            ? scheme.warn
            : scheme.ok;
    final left = b - f.spentSoFar;
    final perDay = left > 0 ? left / (f.daysRemaining + 1) : 0.0;
    return AlkanCard(
      flat: true,
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Monthly budget', style: AppTypography.h3.copyWith(color: scheme.onSurface)),
          const Spacer(),
          Text('${(used * 100).round()}% used', style: AppTypography.label.copyWith(color: color)),
        ]),
        const SizedBox(height: 10),
        AlkanProgressBar(value: used, color: color, height: 10),
        const SizedBox(height: 10),
        Text(
          left >= 0
              ? '${Formatters.money(left)} left of ${Formatters.money(b)}  ·  about ${Formatters.money(perDay)} a day'
              : '${Formatters.money(-left)} over ${Formatters.money(b)}',
          style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.7)),
        ),
        const SizedBox(height: 4),
        Text(
          'Projected month-end spending: ${Formatters.money(f.projectedSpend)} (estimate)',
          style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55)),
        ),
      ]),
    );
  }

  Widget _weekCard(AppData d, ColorScheme scheme) {
    const names = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final today = DateTime(d.now.year, d.now.month, d.now.day);
    final labels = [for (var i = 6; i >= 0; i--) names[today.subtract(Duration(days: i)).weekday - 1]];
    final total = d.last7.fold<double>(0, (a, b) => a + b);
    return AlkanCard(
      flat: true,
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${Formatters.money(total)} this week',
            style: AppTypography.h3.copyWith(color: scheme.onSurface)),
        const SizedBox(height: 12),
        SizedBox(
          height: 110,
          child: total <= 0
              ? Center(
                  child: Text('No spending in the last 7 days',
                      style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55))))
              : _Bars(values: d.last7, labels: labels, color: scheme.primary),
        ),
      ]),
    );
  }

  Widget _flowCard(AppData d, ColorScheme scheme) {
    final m = d.month;
    final maxV = [m.income, m.expense, 1.0].reduce((a, b) => a > b ? a : b);
    Widget bar(String label, double v, Color c) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(label, style: AppTypography.label.copyWith(color: scheme.onSurface)),
              const Spacer(),
              Text(Formatters.money(v), style: AppTypography.label.copyWith(color: scheme.onSurface)),
            ]),
            const SizedBox(height: 6),
            AlkanProgressBar(value: v / maxV, color: c, height: 10),
          ]),
        );
    return AlkanCard(
      flat: true,
      padding: EdgeInsets.zero,
      child: Column(children: [
        bar('Income', m.income, scheme.ok),
        bar('Expenses', m.expense, scheme.danger),
        Row(children: [
          Text('Net', style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
          const Spacer(),
          Text((m.net >= 0 ? '+' : '−') + Formatters.money(m.net.abs()),
              style: AppTypography.label.copyWith(color: m.net >= 0 ? scheme.ok : scheme.danger)),
        ]),
      ]),
    );
  }

  Widget _categoryCard(AppData d, ColorScheme scheme) {
    final brightness = Theme.of(context).brightness;
    final cats = d.categories;
    final top = cats.take(4).toList();
    return AlkanCard(
      flat: true,
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Where it went', style: AppTypography.h3.copyWith(color: scheme.onSurface)),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 14,
            child: Row(children: [
              for (final c in cats)
                Expanded(
                  flex: (c.share * 1000).round().clamp(1, 1000),
                  child: Container(color: AppColors.categoryColor(c.category, brightness: brightness)),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        for (final c in top)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                      color: AppColors.categoryColor(c.category, brightness: brightness), shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(child: Text(c.category, style: AppTypography.body.copyWith(color: scheme.onSurface))),
              Text('${(c.share * 100).round()}%',
                  style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
              const SizedBox(width: 10),
              Text(Formatters.money(c.total), style: AppTypography.label.copyWith(color: scheme.onSurface)),
            ]),
          ),
      ]),
    );
  }

  Widget _billsCard(AppData d, ColorScheme scheme) {
    final bills = d.upcomingBills();
    return AlkanCard(
      flat: true,
      padding: EdgeInsets.zero,
      onTap: () => _push(const BillsScreen()),
      child: Column(children: [
        for (final b in bills)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Icon(Icons.receipt_long_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(b.title, style: AppTypography.body.copyWith(color: scheme.onSurface))),
              Text(
                  () {
                    final days = b.daysUntilDue(d.now);
                    return days < 0 ? 'overdue' : days == 0 ? 'today' : days == 1 ? 'tomorrow' : 'in $days d';
                  }(),
                  style: AppTypography.caption.copyWith(
                      color: b.daysUntilDue(d.now) <= b.reminderDays ? scheme.warn : scheme.onSurface.withValues(alpha: 0.6))),
              const SizedBox(width: 10),
              Text(Formatters.money(b.amount), style: AppTypography.label.copyWith(color: scheme.onSurface)),
            ]),
          ),
      ]),
    );
  }

  Widget _goalsCard(AppData d, ColorScheme scheme) {
    return AlkanCard(
      flat: true,
      padding: EdgeInsets.zero,
      onTap: () => _push(const GoalsScreen()),
      child: Column(children: [
        for (final g in d.goals.take(2))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(g.name, style: AppTypography.label.copyWith(color: scheme.onSurface))),
                Text('${(g.progress * 100).round()}%', style: AppTypography.caption.copyWith(color: scheme.primary)),
              ]),
              const SizedBox(height: 6),
              AlkanProgressBar(value: g.progress, color: scheme.primary, height: 8),
            ]),
          ),
      ]),
    );
  }

  Widget _recentCard(AppData d, ColorScheme scheme) {
    final recent = ([...d.expenses]..sort((a, b) => b.expenseDate.compareTo(a.expenseDate))).take(5).toList();
    if (recent.isEmpty) {
      return AlkanCard(
        flat: true,
        padding: EdgeInsets.zero,
        child: Column(children: [
          const AlkanCompanion(size: 150, mood: AlkanMood.encouraging, showBubble: false),
          Text('No expenses yet', style: AppTypography.h3.copyWith(color: scheme.onSurface)),
          const SizedBox(height: 4),
          Text('Log your first one. It takes a few seconds.',
              style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.65))),
          const SizedBox(height: AppSpacing.md),
          IosPrimaryButton(label: 'Add expense', onTap: () => _push(const AddExpenseScreen())),
        ]),
      );
    }
    final brightness = Theme.of(context).brightness;
    return AlkanCard(
      flat: true,
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (var i = 0; i < recent.length; i++) ...[
          if (i > 0) Divider(height: 1, color: scheme.onSurface.withValues(alpha: 0.06)),
          InkWell(
            onTap: () => _openExpense(recent[i]),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.categoryColor(recent[i].category, brightness: brightness).withValues(alpha: 0.15),
                  child: Icon(Icons.north_east_rounded, size: 16,
                      color: AppColors.categoryColor(recent[i].category, brightness: brightness)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                        (recent[i].merchant?.trim().isNotEmpty ?? false) ? recent[i].merchant! : recent[i].category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.label.copyWith(color: scheme.onSurface)),
                    Text('${recent[i].category} · ${Formatters.relativeDate(recent[i].expenseDate)}',
                        style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                  ]),
                ),
                Text('−${Formatters.money(recent[i].amount)}',
                    style: AppTypography.label.copyWith(color: scheme.onSurface)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Animated 7-day bar chart (no chart package needed).
class _Bars extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final Color color;
  const _Bars({required this.values, required this.labels, required this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxV = values.fold<double>(1, (a, b) => b > a ? b : a);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Semantics(
                      label: '${labels[i]}: ${Formatters.money(values[i])}',
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: values[i] / maxV),
                        duration: Duration(milliseconds: 500 + i * 60),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, __) => FractionallySizedBox(
                          heightFactor: v.clamp(0.03, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: i == values.length - 1 ? color : color.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(labels[i],
                    style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55))),
              ]),
            ),
          ),
      ],
    );
  }
}


/// Placeholder shaped like the real dashboard, shown while data loads.
class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, AppSpacing.lg, AppSpacing.screenPadding, 0),
      children: const [
        Skeleton(width: 140, height: 12),
        SizedBox(height: 10),
        Skeleton(width: 200, height: 28, radius: 10),
        SizedBox(height: 28),
        Skeleton(width: 100, height: 11),
        SizedBox(height: 10),
        Skeleton(width: 220, height: 44, radius: 12),
        SizedBox(height: 28),
        Row(children: [
          Expanded(child: Skeleton(height: 34)),
          SizedBox(width: 24),
          Expanded(child: Skeleton(height: 34)),
          SizedBox(width: 24),
          Expanded(child: Skeleton(height: 34)),
        ]),
        SizedBox(height: 28),
        Skeleton(height: 110, radius: 16),
        SizedBox(height: 24),
        Skeleton(height: 120, radius: 16),
      ],
    );
  }
}
