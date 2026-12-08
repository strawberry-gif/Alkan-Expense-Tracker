import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/receipt_store.dart';
import '../theme/app_spacing.dart';
import '../theme/ios_kit.dart';

void showReceiptFullscreen(BuildContext context, String path) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(children: [
        Positioned.fill(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(child: Image.file(File(path), fit: BoxFit.contain)),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: IconButton(
              tooltip: 'Close',
              color: Colors.white,
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.pop(ctx),
            ),
          ),
        ),
      ]),
    ),
  );
}

/// Attach / preview / remove control for add & edit forms. [path] is either a
/// freshly picked temporary file or the already stored receipt.
class ReceiptField extends StatelessWidget {
  final String? path;
  final ValueChanged<String?> onChanged;
  final bool enabled;

  const ReceiptField({super.key, required this.path, required this.onChanged, this.enabled = true});

  Future<void> _choose(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    final picked = await ReceiptStore.pick(source);
    if (picked != null) {
      onChanged(picked);
    } else if (context.mounted) {
      IosKit.snack(context, 'Could not get a photo.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink(); // receipts need device storage
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IosKit.fieldLabel('Receipt (optional)', scheme),
        const SizedBox(height: 8),
        if (path == null)
          OutlinedButton.icon(
            onPressed: enabled ? () => _choose(context) : null,
            icon: const Icon(Icons.receipt_long_rounded),
            label: const Text('Attach receipt'),
          )
        else
          Row(children: [
            GestureDetector(
              onTap: () => showReceiptFullscreen(context, path!),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(File(path!), width: 72, height: 72, fit: BoxFit.cover,
                    cacheWidth: 216,
                    errorBuilder: (_, __, ___) => const SizedBox(width: 72, height: 72, child: Icon(Icons.broken_image_rounded))),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            TextButton(onPressed: enabled ? () => _choose(context) : null, child: const Text('Replace')),
            TextButton(onPressed: enabled ? () => onChanged(null) : null, child: const Text('Remove')),
          ]),
      ]),
    );
  }
}

/// Read-only receipt preview for the detail screen. Renders nothing if the
/// expense has no receipt.
class ReceiptSection extends StatefulWidget {
  final String txnUuid;
  const ReceiptSection({super.key, required this.txnUuid});

  @override
  State<ReceiptSection> createState() => _ReceiptSectionState();
}

class _ReceiptSectionState extends State<ReceiptSection> {
  late final Future<String?> _path =
      kIsWeb ? Future<String?>.value(null) : ReceiptStore.pathFor(widget.txnUuid);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<String?>(
      future: _path,
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: AppSpacing.xxl),
          Text('RECEIPT', style: IosKit.kicker(scheme)),
          const SizedBox(height: AppSpacing.sm),
          GestureDetector(
            onTap: () => showReceiptFullscreen(context, p),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(File(p), height: 220, width: double.infinity, fit: BoxFit.cover,
                  cacheWidth: 900,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          ),
        ]);
      },
    );
  }
}
