import 'package:flutter/material.dart';

import '../../alerts/alert_rules.dart';
import '../../alkan/alkan_companion.dart';
import '../../alkan/alkan_reactor.dart';
import '../../services/app_data_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../widgets/alkan_kit.dart';

/// In-app alert centre. Alerts are computed from live data by [AlertRules]
/// and each kind can be switched off. (System push notifications are not
/// part of this version.)
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  AppData? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await AppDataService.load();
      if (mounted) setState(() { _data = d; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(String key, bool v) async {
    await AlertPrefsStore.save(key, v);
    await _load();
  }

  (IconData, Color) _style(AlertItem a, ColorScheme scheme) => switch (a.severity) {
        AlertSeverity.critical => (Icons.error_rounded, AppColors.error),
        AlertSeverity.warning => (Icons.warning_amber_rounded, AppColors.warning),
        AlertSeverity.positive => (Icons.emoji_events_rounded, AppColors.success),
        AlertSeverity.info => (Icons.insights_rounded, scheme.primary),
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = _data?.alertPrefs ?? const AlertPrefs();
    final alerts = _data?.alerts ?? const <AlertItem>[];
    Widget sw(String label, String key, bool v) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(label),
          value: v,
          onChanged: (x) => _toggle(key, x),
        );
    return AlkanScaffold(
      title: 'Alerts',
      subtitle: 'Only what matters, never spam',
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 40),
              children: [
                if (alerts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: Column(children: [
                      const AlkanCompanion(size: 150, mood: AlkanMood.happy, showBubble: false),
                      Text('All clear', style: AppTypography.h2.copyWith(color: scheme.onSurface)),
                      Text('Nothing needs your attention right now.',
                          style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.65))),
                    ]),
                  ),
                for (var i = 0; i < alerts.length; i++)
                  Reveal(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Builder(builder: (context) {
                        final (icon, color) = _style(alerts[i], scheme);
                        return AlkanCard(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            CircleAvatar(
                                radius: 18, backgroundColor: color.withValues(alpha: 0.14), child: Icon(icon, size: 20, color: color)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(alerts[i].title, style: AppTypography.label.copyWith(color: scheme.onSurface)),
                                const SizedBox(height: 2),
                                Text(alerts[i].body,
                                    style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.7))),
                              ]),
                            ),
                          ]),
                        );
                      }),
                    ),
                  ),
                const SectionHeader('Alert settings'),
                AlkanCard(
                  child: Column(children: [
                    sw('Budget limits', 'budget', p.budget),
                    sw('Upcoming bills', 'bills', p.bills),
                    sw('Savings milestones', 'goals', p.goals),
                    sw('Unusual spending', 'unusual', p.unusual),
                    sw('Weekly recap (Mondays)', 'recap', p.recap),
                  ]),
                ),
                const SizedBox(height: 8),
                Text('Alerts appear here and as Alkan reactions. Phone notifications are not enabled in this version.',
                    style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55))),
              ],
            ),
    );
  }
}
