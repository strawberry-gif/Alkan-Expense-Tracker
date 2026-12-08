import 'dart:async';

import 'package:flutter/material.dart';

import '../../alkan/alkan_brain.dart';
import '../../alkan/alkan_companion.dart';
import '../../alkan/alkan_reactor.dart';
import '../../assistant/assistant_responder.dart';
import '../../database/alkan_store.dart';
import '../../services/app_data_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/ios_kit.dart';
import '../../widgets/alkan_kit.dart';

class _Msg {
  final bool user;
  String text;
  _Msg(this.user, this.text);
}

/// Conversational assistant. Answers are computed from the user's own data
/// by [AssistantResponder] (exact figures, labelled estimates). No cloud call
/// and no language model is involved, so it works fully offline.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _store = AlkanStore.instance;
  final _brain = AlkanBrain.instance;
  final List<_Msg> _msgs = [];
  List<String> _suggestions = AssistantResponder.suggestions;
  bool _busy = false;
  Timer? _typer;

  @override
  void initState() {
    super.initState();
    _brain.fire(AlkanEvent.assistantOpened);
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final h = await _store.chatHistory();
      if (!mounted) return;
      setState(() {
        _msgs.addAll(h.map((m) => _Msg(m.fromUser, m.text)));
      });
      _toEnd();
    } catch (_) {}
  }

  @override
  void dispose() {
    _typer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _msgs.add(_Msg(true, text));
      _suggestions = const [];
    });
    _toEnd();
    unawaited(_store.addChat(fromUser: true, text: text).catchError((_) {}));

    _brain.fire(AlkanEvent.analysisStarted);
    try {
      final started = DateTime.now();
      final data = await AppDataService.load();
      final answer = AssistantResponder.answer(text, data.snapshot, now: DateTime.now());
      // A short beat so "thinking" is visible and the reply doesn't feel abrupt.
      final spent = DateTime.now().difference(started);
      if (spent < const Duration(milliseconds: 700)) {
        await Future<void>.delayed(const Duration(milliseconds: 700) - spent);
      }
      if (!mounted) return;
      _brain.fire(AlkanEvent.aiResponding);
      final msg = _Msg(false, '');
      setState(() => _msgs.add(msg));
      await _reveal(msg, answer.text);
      unawaited(_store.addChat(fromUser: false, text: answer.text).catchError((_) {}));
      if (!mounted) return;
      setState(() {
        _suggestions = answer.followUps.isNotEmpty
            ? answer.followUps
            : AssistantResponder.suggestions.take(4).toList();
      });
      _brain.fire(AlkanEvent.analysisDone);
    } catch (_) {
      if (mounted) {
        setState(() => _msgs.add(_Msg(false, 'Sorry, I couldn\'t read your data just now. Please try again.')));
      }
      _brain.fire(AlkanEvent.errorOccurred);
    } finally {
      if (mounted) setState(() => _busy = false);
      _toEnd();
    }
  }

  Future<void> _reveal(_Msg msg, String full) {
    final done = Completer<void>();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      setState(() => msg.text = full);
      done.complete();
      return done.future;
    }
    var i = 0;
    final step = (full.length / 70).ceil().clamp(1, 6);
    _typer = Timer.periodic(const Duration(milliseconds: 22), (t) {
      i = (i + step).clamp(0, full.length);
      if (!mounted) {
        t.cancel();
        if (!done.isCompleted) done.complete();
        return;
      }
      setState(() => msg.text = full.substring(0, i));
      _toEnd();
      if (i >= full.length) {
        t.cancel();
        done.complete();
      }
    });
    return done.future;
  }

  Future<void> _clear() async {
    await _store.clearChat();
    if (!mounted) return;
    setState(() {
      _msgs.clear();
      _suggestions = AssistantResponder.suggestions;
    });
  }

  void _about() {
    showAlkanSheet<void>(context, title: 'How Alkan answers', builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      Widget line(String t) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Text(t, style: AppTypography.body.copyWith(color: scheme.onSurface)),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        line('Alkan reads your transactions, budgets, bills, goals and debts stored on this phone and calculates every figure itself.'),
        line('Projections and affordability checks are estimates and are labelled that way.'),
        line('Nothing is sent to a server, and it works without internet.'),
        line('This is a rule-based analysis engine, not a large language model. It understands the questions in the suggestions and close variations of them.'),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlkanScaffold(
      title: 'Alkan AI',
      subtitle: 'Your money, calculated on this phone',
      actions: [
        IosIconButton(icon: Icons.info_outline_rounded, onTap: _about),
        const SizedBox(width: 8),
        if (_msgs.isNotEmpty) IosIconButton(icon: Icons.delete_outline_rounded, onTap: _clear),
      ],
      body: Column(
        children: [
          const AlkanCompanion(size: 120, showBubble: false),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 4, AppSpacing.screenPadding, AppSpacing.md),
              children: [
                if (_msgs.isEmpty)
                  _bubble(context, false,
                      'Hi, I\'m Alkan. Ask me about your spending, budget, bills or goals. I\'ll use your real numbers.'),
                for (final m in _msgs) _bubble(context, m.user, m.text),
                if (_busy && (_msgs.isEmpty || _msgs.last.user)) _typing(scheme),
              ],
            ),
          ),
          if (_suggestions.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenPadding),
                itemCount: _suggestions.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => IosKit.chip(
                  label: _suggestions[i],
                  selected: false,
                  accent: scheme.primary,
                  scheme: scheme,
                  onTap: () => _send(_suggestions[i]),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.screenPadding, 8, AppSpacing.screenPadding, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      enabled: !_busy,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      style: IosKit.inputStyle(scheme),
                      decoration: IosKit.inputDecoration(
                          scheme: scheme, hint: 'Ask Alkan about your money'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Semantics(
                    button: true,
                    label: 'Send',
                    child: IosIconButton(
                      icon: Icons.arrow_upward_rounded,
                      size: 48,
                      color: scheme.primary,
                      onTap: _busy ? null : () => _send(_input.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _typing(ColorScheme scheme) => Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Alkan is thinking…',
              style: AppTypography.caption.copyWith(color: scheme.onSurface.withValues(alpha: 0.55))),
        ),
      );

  Widget _bubble(BuildContext context, bool user, String text) {
    final scheme = Theme.of(context).colorScheme;
    final dark = alkanIsDark(context);
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        decoration: BoxDecoration(
          color: user
              ? scheme.primary
              : (dark ? scheme.surfaceContainerHighest : scheme.surfaceContainerHigh),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(user ? 18 : 4),
            bottomRight: Radius.circular(user ? 4 : 18),
          ),
        ),
        child: Text(
          text.isEmpty ? '…' : text,
          style: AppTypography.body.copyWith(
            color: user ? scheme.onPrimary : scheme.onSurface,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}
