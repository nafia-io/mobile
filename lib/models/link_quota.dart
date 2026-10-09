import 'package:intl/intl.dart';

/// Where the user stands against the bank-connection cap — `GET
/// /finances/connections`'s `linkQuota`. A connection is a Plaid Item (one
/// login to one bank, however many accounts); Plaid bills per Item per month,
/// so one disconnected this month still holds its slot until [resetsAt].
class LinkQuota {
  final int limit;
  final int active;

  /// Disconnected this month; still counted until [resetsAt].
  final int pendingRelease;
  final int remaining;
  final bool canLink;

  /// The start of next UTC month — when pending slots free up.
  final DateTime resetsAt;

  const LinkQuota({
    required this.limit,
    required this.active,
    required this.pendingRelease,
    required this.remaining,
    required this.canLink,
    required this.resetsAt,
  });

  factory LinkQuota.fromJson(Map<String, dynamic> json) => LinkQuota(
    limit: (json['limit'] as num).toInt(),
    active: (json['active'] as num? ?? 0).toInt(),
    pendingRelease: (json['pendingRelease'] as num? ?? 0).toInt(),
    remaining: (json['remaining'] as num? ?? 0).toInt(),
    canLink: json['canLink'] as bool? ?? false,
    resetsAt: DateTime.parse(json['resetsAt'] as String),
  );

  int get used => active + pendingRelease;

  String get usageLabel => '$used of $limit';

  // Local, because the slot frees at that instant: west of UTC it is still
  // the previous evening, and the date must match the user's own calendar.
  String get resetLabel => DateFormat('MMM d').format(resetsAt.toLocal());

  String? get pendingNote {
    if (pendingRelease <= 0) return null;
    return pendingRelease == 1
        ? '1 bank you disconnected still counts until $resetLabel.'
        : '$pendingRelease banks you disconnected still count until $resetLabel.';
  }

  String get fullMessage {
    if (active > 0) {
      return 'You\'ve used all $limit bank connections. Disconnecting a bank '
          'won\'t free a slot until $resetLabel, but you can still add '
          'accounts to the banks you\'ve already connected.';
    }
    return 'You\'ve used all $limit bank connections this month. Banks you '
        'disconnected keep counting until $resetLabel, when you can connect '
        'a new one.';
  }

  String disconnectWarning(String bankName) =>
      disconnectWarningFor(this, bankName);

  /// Shown when deleting a bank's last account, which disconnects the bank.
  static String disconnectWarningFor(LinkQuota? quota, String bankName) {
    final until = quota == null
        ? 'until the start of next month'
        : 'until ${quota.resetLabel}';
    final limit = quota == null
        ? 'your bank connection limit'
        : 'your limit of ${quota.limit} bank connections';
    return 'This is the last account at $bankName, so the bank will be '
        'disconnected. It keeps counting toward $limit $until — reconnecting '
        'it later uses a new connection.';
  }
}
