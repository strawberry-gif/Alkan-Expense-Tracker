import 'package:flutter/material.dart';

import '../../services/category_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/ios_kit.dart';
import '../../utils/constants.dart';
import '../../widgets/alkan_kit.dart';

/// Add or remove your own expense categories and income sources.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  @override
  void initState() {
    super.initState();
    CategoryStore.load();
    CategoryStore.changes.addListener(_refresh);
  }

  @override
  void dispose() {
    CategoryStore.changes.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _add(bool income) async {
    final name = TextEditingController();
    String? error;
    await showAlkanSheet<void>(
      context,
      title: income ? 'New income source' : 'New expense category',
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final scheme = Theme.of(ctx).colorScheme;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AlkanField(
            label: 'Name',
            controller: name,
            hint: income ? 'e.g. Commissions' : 'e.g. Pets',
            autofocus: true,
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(error!, style: TextStyle(color: scheme.error)),
            ),
          IosPrimaryButton(
            label: 'Add',
            onTap: () async {
              final e = await CategoryStore.add(income: income, name: name.text);
              if (e != null) return setS(() => error = e);
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ]);
      }),
    );
  }

  Widget _section(String title, bool income, ColorScheme scheme) {
    final defaults = income ? AppConstants.incomeSources : AppConstants.defaultCategories;
    final custom = income ? CategoryStore.customIncome : CategoryStore.customExpense;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(title, action: '+ Add', onAction: () => _add(income)),
      AlkanCard(
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in defaults)
            Chip(
              label: Text(c),
              backgroundColor: scheme.onSurface.withValues(alpha: 0.06),
              side: BorderSide.none,
            ),
          for (final c in custom)
            InputChip(
              label: Text(c),
              avatar: CircleAvatar(
                  radius: 6,
                  backgroundColor: AppColors.categoryColor(c, brightness: scheme.brightness)),
              backgroundColor: scheme.primary.withValues(alpha: 0.10),
              side: BorderSide.none,
              deleteButtonTooltipMessage: 'Remove $c',
              onDeleted: () => CategoryStore.remove(income: income, name: c),
            ),
        ]),
      ),
      if (custom.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Tap + Add to create your own.',
              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55))),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlkanScaffold(
      title: 'Categories',
      subtitle: 'Your own labels',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 0, AppSpacing.screenPadding, 40),
        children: [
          _section('Expense categories', false, scheme),
          _section('Income sources', true, scheme),
          const SizedBox(height: AppSpacing.lg),
          Text(
              'Removing a custom category never changes past transactions. They keep their label.',
              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55))),
        ],
      ),
    );
  }
}
