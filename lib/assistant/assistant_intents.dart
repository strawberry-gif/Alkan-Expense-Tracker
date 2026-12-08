import 'assistant_models.dart';

/// Rule-based intent detection. This only decides *which calculation to run*;
/// it never produces numbers itself.
class AssistantIntents {
  AssistantIntents._();

  static final _rules = <AssistantIntent, List<RegExp>>{
    AssistantIntent.canAfford: [
      RegExp(r'\b(can|could|should) i (afford|buy|get|spend)'),
      RegExp(r'\bafford\b'),
      RegExp(r'\bworth\s*(of)?\s*[₱p]?\s*\d'),
    ],
    AssistantIntent.whyIncrease: [
      RegExp(r'\bwhy\b.*\b(increase|increased|higher|more|up|went up|rise|rose)\b'),
      RegExp(r'\b(increase|increased|higher)\b.*\b(expense|spending|spent)'),
    ],
    AssistantIntent.whatToReduce: [
      RegExp(r'\b(reduce|cut|trim|lower|save on|spend less|cut back)\b'),
      RegExp(r'\bwhat should i\b.*\b(reduce|cut|change)\b'),
    ],
    AssistantIntent.projection: [
      RegExp(r'\b(project|projected|projection|forecast|end of (the )?month|by the end|will i (spend|end))\b'),
      RegExp(r'\bexpected (spending|expenses)\b'),
    ],
    AssistantIntent.canSave: [
      RegExp(r'\b(how much|can i|could i)\b.*\bsave\b'),
      RegExp(r'\bsavings? (this|for the) month\b'),
    ],
    AssistantIntent.leftThisMonth: [
      RegExp(r'\b(left|remaining|remain)\b.*\b(month|budget)\b'),
      RegExp(r'\bhow much (do i have|is) left\b'),
      RegExp(r'\bleft (for|this) (the )?month\b'),
    ],
    AssistantIntent.upcomingBills: [
      RegExp(r'\b(bill|bills|due|upcoming|subscription|subscriptions|payment|payments)\b'),
    ],
    AssistantIntent.topCategory: [
      RegExp(r'\b(which|what)\b.*\bcategor'),
      RegExp(r'\b(most|biggest|largest|top)\b.*\b(spend|spending|category|expense)'),
      RegExp(r'\bconsum(e|ing)\b.*\bmoney\b'),
    ],
    AssistantIntent.spentToday: [RegExp(r'\btoday\b')],
    AssistantIntent.spentThisWeek: [RegExp(r'\b(this|last|past) week\b|\bweekly\b')],
    AssistantIntent.spentThisMonth: [
      RegExp(r'\b(this|current) month\b.*\b(spend|spent|expense)'),
      RegExp(r'\b(how much)\b.*\b(spend|spent)\b'),
    ],
    AssistantIntent.balance: [
      RegExp(r'\b(balance|net worth|how much (money )?do i have)\b'),
    ],
    AssistantIntent.goals: [RegExp(r'\b(goal|goals|saving for|target)\b')],
    AssistantIntent.debts: [RegExp(r'\b(debt|debts|owe|loan|loans|utang)\b')],
    AssistantIntent.unusual: [
      RegExp(r'\b(unusual|weird|strange|suspicious|anomal|spike|outlier)'),
    ],
    AssistantIntent.help: [
      RegExp(r'^\s*(hi|hello|hey|help|what can you do)\b'),
    ],
  };

  /// Higher number wins when several rules match (more specific first).
  static const _order = [
    AssistantIntent.canAfford,
    AssistantIntent.whyIncrease,
    AssistantIntent.whatToReduce,
    AssistantIntent.projection,
    AssistantIntent.canSave,
    AssistantIntent.leftThisMonth,
    AssistantIntent.unusual,
    AssistantIntent.topCategory,
    AssistantIntent.upcomingBills,
    AssistantIntent.debts,
    AssistantIntent.goals,
    AssistantIntent.balance,
    AssistantIntent.spentToday,
    AssistantIntent.spentThisWeek,
    AssistantIntent.spentThisMonth,
    AssistantIntent.help,
  ];

  static AssistantIntent detect(String question) {
    final q = question.toLowerCase();
    for (final intent in _order) {
      for (final r in _rules[intent]!) {
        if (r.hasMatch(q)) return intent;
      }
    }
    return AssistantIntent.unknown;
  }

  /// Pulls a peso amount out of text: "₱3,000", "php 3000", "3k", "1.5k".
  static double? extractAmount(String text) {
    final m = RegExp(
      r'(?:₱|php|p)?\s*(\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?)\s*(k)?\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (m == null) return null;
    var v = double.tryParse(m.group(1)!.replaceAll(',', ''));
    if (v == null) return null;
    if (m.group(2) != null) v *= 1000;
    return v;
  }
}
