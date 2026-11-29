import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/ios_kit.dart';
import '../utils/formatters.dart';

/// Shared building blocks so every new screen has the same structure,
/// spacing, surfaces and motion.

bool alkanIsDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// Screen frame: ambient background, safe area, consistent header.
class AlkanScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;
  final Widget? floating;
  final bool showBack;

  const AlkanScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.floating,
    this.showBack = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canPop = showBack && Navigator.of(context).canPop();
    return Theme(
      data: IosKit.theme(context),
      child: Scaffold(
        backgroundColor: scheme.surface,
        floatingActionButton: floating,
        body: Stack(
          children: [
            IosKit.ambientBackground(scheme),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenPadding, AppSpacing.md, AppSpacing.screenPadding, AppSpacing.sm),
                    child: Row(
                      children: [
                        if (canPop) ...[
                          IosIconButton(
                            icon: Icons.arrow_back_ios_new_rounded,
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: AppSpacing.md),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.h1.copyWith(color: scheme.onSurface)),
                              if (subtitle != null)
                                Text(subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption.copyWith(
                                        color: scheme.onSurface.withValues(alpha: 0.6))),
                            ],
                          ),
                        ),
                        ...actions,
                      ],
                    ),
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AlkanCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  final Gradient? gradient;
  final Color? borderColor;

  const AlkanCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.onTap,
    this.color,
    this.gradient,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final dark = alkanIsDark(context);
    final scheme = Theme.of(context).colorScheme;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? (dark ? AppColors.darkSurface : AppColors.lightSurface)) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
            color: borderColor ?? scheme.onSurface.withValues(alpha: dark ? 0.08 : 0.06)),
        boxShadow: AppColors.softShadow(dark: dark),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return PressableOpacity(onTap: onTap, pressedOpacity: 0.85, child: box);
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, AppSpacing.xl, 2, AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: AppTypography.h3.copyWith(color: scheme.onSurface)),
          ),
          if (action != null)
            PressableOpacity(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                child: Text(action!,
                    style: AppTypography.label.copyWith(color: scheme.primary)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Peso amount that counts up to its value (respects reduced motion).
class AnimatedMoney extends StatelessWidget {
  final double value;
  final TextStyle? style;
  final bool compact;
  const AnimatedMoney(this.value, {super.key, this.style, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    String fmt(double v) => compact ? Formatters.moneyCompact(v) : Formatters.money(v);
    if (reduce) return Text(fmt(value), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 750),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(fmt(v), style: style),
    );
  }
}

class AlkanProgressBar extends StatelessWidget {
  final double value; // 0..1
  final Color color;
  final double height;
  const AlkanProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final v = value.clamp(0.0, 1.0);
    return Semantics(
      value: '${(v * 100).round()} percent',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: Stack(
          children: [
            Container(height: height, color: scheme.onSurface.withValues(alpha: 0.08)),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: v),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (_, x, __) => FractionallySizedBox(
                widthFactor: x,
                child: Container(height: height, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Entrance animation for list items / cards (fade + rise), staggered by [index].
class Reveal extends StatelessWidget {
  final int index;
  final Widget child;
  const Reveal({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) return child;
    final delay = (index.clamp(0, 8)) * 45;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + delay),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: c),
      ),
      child: child,
    );
  }
}

/// Consistent modal bottom sheet frame.
Future<T?> showAlkanSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext) builder,
}) {
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: scheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
          AppSpacing.screenPadding, AppSpacing.md, AppSpacing.screenPadding,
          MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Text(title, style: AppTypography.h2.copyWith(color: scheme.onSurface)),
            const SizedBox(height: AppSpacing.lg),
            builder(ctx),
          ],
        ),
      ),
    ),
  );
}

/// Parses user-typed money ("1,200", "₱500.50"). Returns null if invalid.
double? parseMoney(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[₱,\s]'), '');
  final v = double.tryParse(cleaned);
  if (v == null || v.isNaN || v.isInfinite) return null;
  return v;
}

/// Labelled text field using the app's input styling.
class AlkanField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  const AlkanField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.autofocus = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IosKit.fieldLabel(label, scheme),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          autofocus: autofocus,
          onChanged: onChanged,
          style: IosKit.inputStyle(scheme),
          decoration: IosKit.inputDecoration(
            scheme: scheme,
            hint: hint ?? '',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}
