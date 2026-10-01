/// Topics the backend's `NotificationTopic` enum defines — kept in lockstep
/// with `io.nafia.domain.NotificationTopic` since both sides serialize the
/// same SCREAMING_SNAKE wire values.
enum NotificationTopic {
  transactions,
  budgets,
  giving,
  reminders,
  account,
  goals,
  review,
}

extension NotificationTopicWire on NotificationTopic {
  String get wire => switch (this) {
    NotificationTopic.transactions => 'TRANSACTIONS',
    NotificationTopic.budgets => 'BUDGETS',
    NotificationTopic.giving => 'GIVING',
    NotificationTopic.reminders => 'REMINDERS',
    NotificationTopic.account => 'ACCOUNT',
    NotificationTopic.goals => 'GOALS',
    NotificationTopic.review => 'REVIEW',
  };

  /// Settings-screen label — product vocabulary: "masjid funds", never
  /// "causes"/"charities".
  String get label => switch (this) {
    NotificationTopic.transactions => 'Transactions & payments',
    NotificationTopic.budgets => 'Budgets & insights',
    NotificationTopic.giving => 'Giving & masjid funds',
    NotificationTopic.reminders => 'Zakat & reminders',
    NotificationTopic.account => 'Account & security',
    NotificationTopic.goals => 'Savings goals',
    NotificationTopic.review => 'Transaction review',
  };

  String get subtitle => switch (this) {
    NotificationTopic.transactions => 'New transactions and bank sync results',
    NotificationTopic.budgets => 'Budget thresholds and monthly summaries',
    NotificationTopic.giving => 'Sadaqah, round-ups, and masjid fund updates',
    NotificationTopic.reminders => 'Zakat due dates and other deen reminders',
    NotificationTopic.account => 'Sign-ins and bank reconnection alerts',
    NotificationTopic.goals => 'When a savings goal is fully funded',
    // Only the push: the review deck and the unseen markers in Wallet stay
    // on whether or not this is.
    NotificationTopic.review => 'When new transactions are ready to review',
  };

  static NotificationTopic? fromWire(String wire) => switch (wire) {
    'TRANSACTIONS' => NotificationTopic.transactions,
    'BUDGETS' => NotificationTopic.budgets,
    'GIVING' => NotificationTopic.giving,
    'REMINDERS' => NotificationTopic.reminders,
    'ACCOUNT' => NotificationTopic.account,
    'GOALS' => NotificationTopic.goals,
    'REVIEW' => NotificationTopic.review,
    _ => null,
  };
}

/// Mirrors `io.nafia.domain.NotificationPreferences`. [notificationsEnabled]
/// is a top-level kill switch, deliberately separate from [topics] — see the
/// backend doc comment: a future topic must never resurrect a user who
/// opted out via the master switch.
class NotificationPreferences {
  final bool notificationsEnabled;
  final Map<NotificationTopic, bool> topics;

  const NotificationPreferences({
    this.notificationsEnabled = true,
    this.topics = const {},
  });

  /// True when [topic] should be delivered — unset topics default to on,
  /// matching the server's `allows()`.
  bool allows(NotificationTopic topic) =>
      notificationsEnabled && (topics[topic] ?? true);

  NotificationPreferences copyWith({
    bool? notificationsEnabled,
    Map<NotificationTopic, bool>? topics,
  }) => NotificationPreferences(
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    topics: topics ?? this.topics,
  );

  /// Returns a copy with [topic] set to [enabled].
  NotificationPreferences withTopic(NotificationTopic topic, bool enabled) =>
      copyWith(topics: {...topics, topic: enabled});

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    final rawTopics = (json['topics'] as Map<String, dynamic>?) ?? const {};
    return NotificationPreferences(
      notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
      topics: {
        for (final entry in rawTopics.entries)
          if (NotificationTopicWire.fromWire(entry.key) != null)
            NotificationTopicWire.fromWire(entry.key)!: entry.value as bool,
      },
    );
  }

  Map<String, dynamic> toJson() => {
    'notificationsEnabled': notificationsEnabled,
    'topics': {for (final entry in topics.entries) entry.key.wire: entry.value},
  };
}
