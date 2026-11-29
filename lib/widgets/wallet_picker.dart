import 'package:flutter/material.dart';

import '../database/alkan_store.dart';
import '../models/alkan_models.dart';
import '../theme/ios_kit.dart';

/// Optional "which wallet?" chips for add/edit forms. Shows nothing until the
/// user has created at least one wallet, so the basic flow stays fast.
class WalletPickerField extends StatefulWidget {
  final int? selected;
  final ValueChanged<int?> onChanged;
  final bool enabled;
  final Color? accent;

  const WalletPickerField({
    super.key,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    this.accent,
  });

  @override
  State<WalletPickerField> createState() => _WalletPickerFieldState();
}

class _WalletPickerFieldState extends State<WalletPickerField> {
  List<Wallet> _wallets = const [];

  @override
  void initState() {
    super.initState();
    AlkanStore.instance.wallets().then((w) {
      if (mounted) setState(() => _wallets = w);
    }).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    if (_wallets.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final accent = widget.accent ?? scheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IosKit.fieldLabel('Wallet', scheme),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          IosKit.chip(
            label: 'None',
            selected: widget.selected == null,
            accent: accent,
            scheme: scheme,
            onTap: widget.enabled ? () => widget.onChanged(null) : null,
          ),
          for (final w in _wallets)
            IosKit.chip(
              label: w.name,
              selected: widget.selected == w.localId,
              accent: accent,
              scheme: scheme,
              showCheck: true,
              onTap: widget.enabled ? () => widget.onChanged(w.localId) : null,
            ),
        ]),
      ]),
    );
  }
}
