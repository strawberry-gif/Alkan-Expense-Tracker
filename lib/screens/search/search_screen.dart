import 'package:flutter/material.dart';

import '../../database/alkan_store.dart';
import '../../services/category_store.dart';
import '../../finance/search_filter.dart';
import '../../models/alkan_models.dart';
import '../../services/app_data_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/ios_kit.dart';
import '../../utils/formatters.dart';
import '../../widgets/alkan_kit.dart';

/// Global search across expenses and income, with filters.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _text = TextEditingController();
  List<SearchItem> _all = [];
  List<Wallet> _wallets = [];
  bool _loading = true;
  bool? _incomeOnly;
  String? _category;
  int? _walletId;
  DateTimeRange? _range;
  final _min = TextEditingController();
  final _max = TextEditingController();
  bool _showFilters = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await AppDataService.load();
      final links = await AlkanStore.instance.walletLinks();
      final wallets = await AlkanStore.instance.wallets(includeArchived: true);
      final names = {for (final w in wallets) w.localId!: w.name};
      final items = <SearchItem>[
        for (final e in data.expenses)
          if (e.deletedAt == null)
            SearchItem(
              id: e.clientUuid,
              isIncome: false,
              title: (e.merchant?.trim().isNotEmpty ?? false) ? e.merchant! : e.category,
              category: e.category,
              merchant: e.merchant,
              note: e.description,
              amount: e.amount,
              date: e.expenseDate,
              walletId: links['expense:${e.clientUuid}'],
              walletName: names[links['expense:${e.clientUuid}']],
            ),
        for (final i in data.incomes)
          if (i.deletedAt == null)
            SearchItem(
              id: i.clientUuid,
              isIncome: true,
              title: i.source,
              category: i.source,
              note: i.description,
              amount: i.amount,
              date: i.incomeDate,
              walletId: links['income:${i.clientUuid}'],
              walletName: names[links['income:${i.clientUuid}']],
            ),
      ];
      if (!mounted) return;
      setState(() {
        _all = items;
        _wallets = wallets;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  SearchQuery get _query => SearchQuery(
        text: _text.text,
        incomeOnly: _incomeOnly,
        category: _category,
        from: _range?.start,
        to: _range?.end,
        walletId: _walletId,
        minAmount: _min.text.trim().isEmpty ? null : parseMoney(_min.text),
        maxAmount: _max.text.trim().isEmpty ? null : parseMoney(_max.text),
      );

  void _reset() {
    setState(() {
      _text.clear();
      _incomeOnly = null;
      _category = null;
      _walletId = null;
      _range = null;
      _min.clear();
      _max.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final results = SearchFilter.apply(_all, _query);
    final cats = {...CategoryStore.expense, ...CategoryStore.income, ..._all.map((e) => e.category)}.toList()..sort();
    final spent = results.where((r) => !r.isIncome).fold<double>(0, (a, r) => a + r.amount);
    final earned = results.where((r) => r.isIncome).fold<double>(0, (a, r) => a + r.amount);

    return AlkanScaffold(
      title: 'Search',
      subtitle: 'Transactions, merchants, notes, wallets',
      actions: [
        IosIconButton(
          icon: _showFilters ? Icons.filter_alt_off_rounded : Icons.tune_rounded,
          onTap: () => setState(() => _showFilters = !_showFilters),
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenPadding),
                child: TextField(
                  controller: _text,
                  onChanged: (_) => setState(() {}),
                  style: IosKit.inputStyle(scheme),
                  decoration: IosKit.inputDecoration(scheme: scheme, hint: 'Search…'),
                ),
              ),
              if (_showFilters)
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 10, AppSpacing.screenPadding, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      IosKit.chip(label: 'All', selected: _incomeOnly == null, accent: scheme.primary, scheme: scheme, onTap: () => setState(() => _incomeOnly = null)),
                      IosKit.chip(label: 'Expenses', selected: _incomeOnly == false, accent: scheme.primary, scheme: scheme, onTap: () => setState(() => _incomeOnly = false)),
                      IosKit.chip(label: 'Income', selected: _incomeOnly == true, accent: scheme.primary, scheme: scheme, onTap: () => setState(() => _incomeOnly = true)),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _category,
                          decoration: const InputDecoration(labelText: 'Category'),
                          items: [
                            const DropdownMenuItem<String?>(value: null, child: Text('Any')),
                            for (final c in cats) DropdownMenuItem<String?>(value: c, child: Text(c)),
                          ],
                          onChanged: (v) => setState(() => _category = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          initialValue: _walletId,
                          decoration: const InputDecoration(labelText: 'Wallet'),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('Any')),
                            for (final w in _wallets) DropdownMenuItem<int?>(value: w.localId, child: Text(w.name)),
                          ],
                          onChanged: (v) => setState(() => _walletId = v),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _min,
                          onChanged: (_) => setState(() {}),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Min ₱'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _max,
                          onChanged: (_) => setState(() {}),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Max ₱'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.date_range_rounded),
                          label: Text(_range == null
                              ? 'Any date'
                              : '${Formatters.shortDate(_range!.start)} – ${Formatters.shortDate(_range!.end)}'),
                          onPressed: () async {
                            final r = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(2000),
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                              initialDateRange: _range,
                            );
                            if (r != null) setState(() => _range = r);
                          },
                        ),
                      ),
                      TextButton(onPressed: _reset, child: const Text('Reset')),
                    ]),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 12, AppSpacing.screenPadding, 4),
                child: Row(children: [
                  Expanded(
                    child: Text('${results.length} result${results.length == 1 ? '' : 's'}',
                        style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                  ),
                  if (spent > 0)
                    Text('−${Formatters.money(spent)}  ',
                        style: AppTypography.caption.copyWith(color: AppColors.error)),
                  if (earned > 0)
                    Text('+${Formatters.money(earned)}',
                        style: AppTypography.caption.copyWith(color: AppColors.success)),
                ]),
              ),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Text(_all.isEmpty ? 'No transactions yet.' : 'Nothing matches.',
                            style: AppTypography.body.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 4, AppSpacing.screenPadding, 40),
                        itemCount: results.length,
                        itemBuilder: (_, i) {
                          final r = results[i];
                          final c = r.isIncome
                              ? AppColors.success
                              : AppColors.categoryColor(r.category, brightness: Theme.of(context).brightness);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: AlkanCard(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: c.withValues(alpha: 0.15),
                                  child: Icon(r.isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, size: 16, color: c),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: AppTypography.label.copyWith(color: scheme.onSurface)),
                                    Text(
                                        '${r.category} · ${Formatters.shortDate(r.date)}${r.walletName == null ? '' : ' · ${r.walletName}'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.6))),
                                  ]),
                                ),
                                Text((r.isIncome ? '+' : '−') + Formatters.money(r.amount),
                                    style: AppTypography.label.copyWith(color: r.isIncome ? AppColors.success : scheme.onSurface)),
                              ]),
                            ),
                          );
                        },
                      ),
              ),
            ]),
    );
  }
}
