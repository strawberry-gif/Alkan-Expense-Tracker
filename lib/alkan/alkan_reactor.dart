/// Pure-Dart decision logic for Alkan's reactions (no Flutter imports, so it
/// is unit-testable). [AlkanBrain] wraps this with timers and notifications.
library;

/// What Alkan is visibly doing.
enum AlkanMood {
  idle,
  greeting,
  happy,
  excited,
  thinking,
  listening,
  responding,
  celebrating,
  concerned,
  budgetWarning,
  sad,
  sleepy,
  error,
  offline,
  loading,
  encouraging,
}

/// Real app events Alkan reacts to.
enum AlkanEvent {
  appOpened,
  dashboardEntered,
  expenseAdded,
  incomeAdded,
  transferDone,
  goalProgress,
  goalReached,
  budgetNear,
  budgetExceeded,
  analysisStarted,
  analysisDone,
  aiResponding,
  assistantOpened,
  emptyState,
  wentOffline,
  backOnline,
  errorOccurred,
  billDueSoon,
  poked,
}

class AlkanReaction {
  final AlkanMood mood;
  final String? message;
  final Duration hold;
  final int priority;
  const AlkanReaction(this.mood, this.message, this.hold, this.priority);
}

class AlkanReactor {
  AlkanReactor({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  final Map<AlkanEvent, DateTime> _lastFired = {};
  AlkanReaction? _active;
  DateTime? _activeUntil;

  /// Minimum gap before the same event may trigger again (anti-spam).
  static const Map<AlkanEvent, Duration> cooldowns = {
    AlkanEvent.appOpened: Duration(minutes: 10),
    AlkanEvent.dashboardEntered: Duration(minutes: 5),
    AlkanEvent.expenseAdded: Duration(seconds: 3),
    AlkanEvent.incomeAdded: Duration(seconds: 3),
    AlkanEvent.transferDone: Duration(seconds: 3),
    AlkanEvent.goalProgress: Duration(seconds: 10),
    AlkanEvent.goalReached: Duration.zero,
    AlkanEvent.budgetNear: Duration(hours: 6),
    AlkanEvent.budgetExceeded: Duration(hours: 6),
    AlkanEvent.analysisStarted: Duration.zero,
    AlkanEvent.analysisDone: Duration.zero,
    AlkanEvent.aiResponding: Duration.zero,
    AlkanEvent.assistantOpened: Duration(seconds: 30),
    AlkanEvent.emptyState: Duration(minutes: 2),
    AlkanEvent.wentOffline: Duration(minutes: 1),
    AlkanEvent.backOnline: Duration(minutes: 1),
    AlkanEvent.errorOccurred: Duration(seconds: 20),
    AlkanEvent.billDueSoon: Duration(hours: 12),
    AlkanEvent.poked: Duration(milliseconds: 900),
  };

  static AlkanReaction _spec(AlkanEvent e, String? detail) {
    switch (e) {
      case AlkanEvent.appOpened:
        return const AlkanReaction(AlkanMood.greeting, 'Hi! Ready when you are.',
            Duration(seconds: 4), 3);
      case AlkanEvent.dashboardEntered:
        return const AlkanReaction(AlkanMood.idle, null, Duration(seconds: 1), 0);
      case AlkanEvent.expenseAdded:
        return AlkanReaction(AlkanMood.happy, detail ?? 'Got it. Logged.',
            const Duration(seconds: 3), 2);
      case AlkanEvent.incomeAdded:
        return AlkanReaction(AlkanMood.excited, detail ?? 'Nice, money in!',
            const Duration(seconds: 3), 2);
      case AlkanEvent.transferDone:
        return const AlkanReaction(AlkanMood.happy,
            'Moved. Transfers don\'t count as spending.', Duration(seconds: 3), 2);
      case AlkanEvent.goalProgress:
        return AlkanReaction(AlkanMood.encouraging,
            detail ?? 'Every bit counts. Nice progress!', const Duration(seconds: 3), 2);
      case AlkanEvent.goalReached:
        return AlkanReaction(AlkanMood.celebrating,
            detail ?? 'You did it! Goal reached!', const Duration(seconds: 6), 6);
      case AlkanEvent.budgetNear:
        return AlkanReaction(AlkanMood.concerned,
            detail ?? 'Your budget is getting close. Worth a look.',
            const Duration(seconds: 5), 4);
      case AlkanEvent.budgetExceeded:
        return AlkanReaction(AlkanMood.budgetWarning,
            detail ?? 'Over budget this time. Let\'s see what we can adjust.',
            const Duration(seconds: 6), 5);
      case AlkanEvent.analysisStarted:
        return const AlkanReaction(AlkanMood.thinking, 'Crunching your numbers…',
            Duration(seconds: 20), 3);
      case AlkanEvent.analysisDone:
        return const AlkanReaction(AlkanMood.idle, null, Duration(seconds: 1), 1);
      case AlkanEvent.aiResponding:
        return const AlkanReaction(AlkanMood.responding, null,
            Duration(seconds: 12), 3);
      case AlkanEvent.assistantOpened:
        return const AlkanReaction(AlkanMood.listening,
            'Ask me anything about your money.', Duration(seconds: 5), 2);
      case AlkanEvent.emptyState:
        return AlkanReaction(AlkanMood.encouraging,
            detail ?? 'Nothing here yet. Add your first one!',
            const Duration(seconds: 4), 1);
      case AlkanEvent.wentOffline:
        return const AlkanReaction(AlkanMood.offline,
            'You\'re offline. Everything still works and will sync later.',
            Duration(seconds: 6), 4);
      case AlkanEvent.backOnline:
        return const AlkanReaction(AlkanMood.happy, 'Back online.',
            Duration(seconds: 3), 2);
      case AlkanEvent.errorOccurred:
        return AlkanReaction(AlkanMood.error,
            detail ?? 'Something went wrong. Please try again.',
            const Duration(seconds: 5), 5);
      case AlkanEvent.billDueSoon:
        return AlkanReaction(AlkanMood.concerned,
            detail ?? 'A bill is due soon.', const Duration(seconds: 5), 3);
      case AlkanEvent.poked:
        return const AlkanReaction(AlkanMood.happy, null, Duration(seconds: 2), 1);
    }
  }

  /// Returns the reaction to show, or null when suppressed by cooldown or by
  /// a still-active, higher-priority reaction.
  AlkanReaction? react(AlkanEvent e, {String? detail}) {
    final now = _clock();
    final cd = cooldowns[e] ?? Duration.zero;
    final last = _lastFired[e];
    if (last != null && now.difference(last) < cd) return null;

    final spec = _spec(e, detail);
    final active = _active;
    if (active != null &&
        _activeUntil != null &&
        now.isBefore(_activeUntil!) &&
        spec.priority < active.priority) {
      return null;
    }
    _lastFired[e] = now;
    _active = spec;
    _activeUntil = now.add(spec.hold);
    return spec;
  }

  void clearActive() {
    _active = null;
    _activeUntil = null;
  }
}
