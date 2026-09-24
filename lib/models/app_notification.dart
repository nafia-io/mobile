/// One thing the *server* has decided to say to this user right now.
///
/// The home banner this replaces was a client-side rule: fetch the round-ups
/// overview, compare its charge date against a hardcoded three-day window, and
/// decide for ourselves when to speak. That put product copy and timing inside a
/// shipped binary — changing our mind about when to tell someone meant every
/// installed app kept its own opinion until it updated — and it could only ever
/// express things an existing endpoint happened to return. Now the decision is
/// made where it is actually known (the sweep that also sends the push) and the
/// app just renders it.
///
/// Everything here is data, not behaviour. [icon] is a slug rather than a
/// codepoint and [style] is a named register rather than a colour, so the app
/// keeps its own theming (and its dark mode) and a server that names something
/// this build has never heard of degrades to a sensible default instead of
/// rendering blank or crashing.
library;

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.icon,
    required this.style,
    this.body,
    this.feedText,
    this.showOnHome = true,
    this.dismissible = true,
    this.actionRoute,
    this.priority = 0,
    required this.createdAt,
    this.expiresAt,
    this.readAt,
  });

  final String id;

  /// Coarse type (`ROUND_UP_SCHEDULED`). Available for branching; nothing needs to.
  final String kind;
  final String title;
  final String? body;

  /// The one-line form for the notifications list, where a card's title-plus-body
  /// reads wrong. Falls back to [body].
  final String? feedText;

  /// Icon slug, mapped by `notificationIconFor`; an unknown one falls back rather
  /// than rendering blank.
  final String icon;
  final NotificationStyle style;

  /// False means this belongs in the notifications list only — [style], [body] and
  /// [dismissible] describe a card that will never be drawn.
  final bool showOnHome;
  final bool dismissible;

  /// A go_router path to push on tap. Validated against the router before use —
  /// see `openNotificationRoute`.
  final String? actionRoute;

  /// Higher sorts first in the stack. The server already returns them ordered.
  final int priority;
  final int createdAt;

  /// When this stops being true, as epoch millis. The server resolves it from the
  /// user's own local target at emit time, so this is already the right instant;
  /// the client only has to stop showing it once passed, so a session left open
  /// overnight doesn't keep a stale card up.
  final int? expiresAt;

  /// When this was first seen, as epoch millis, or null while unread.
  ///
  /// Deliberately not the same thing as dismissal. Dismissing takes a card off the
  /// home deck; the notifications list goes on showing it, so "have I seen this?"
  /// needs its own answer — and that answer is what the bell's badge counts. An
  /// older server omits the key entirely, which reads as unread: the safe default,
  /// since a badge that over-counts is a nuisance and one that under-counts hides
  /// things.
  final int? readAt;

  bool get isUnread => readAt == null;

  String get listText => feedText ?? body ?? title;

  /// Marking read locally — a push tap or an in-app card tap, ahead of (or
  /// without waiting on) the server call that makes it durable. Only ever
  /// moves [readAt] from null to a real instant; there is no un-reading.
  AppNotification withReadAt(int readAt) => AppNotification(
    id: id,
    kind: kind,
    title: title,
    icon: icon,
    style: style,
    body: body,
    feedText: feedText,
    showOnHome: showOnHome,
    dismissible: dismissible,
    actionRoute: actionRoute,
    priority: priority,
    createdAt: createdAt,
    expiresAt: expiresAt,
    readAt: readAt,
  );

  DateTime? get expiresAtDate => expiresAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(expiresAt!);

  bool isExpiredAt(DateTime now) {
    final at = expiresAtDate;
    return at != null && !at.isAfter(now);
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        kind: json['kind'] as String? ?? '',
        title: json['title'] as String? ?? '',
        body: json['body'] as String?,
        feedText: json['feedText'] as String?,
        icon: json['icon'] as String? ?? '',
        style: NotificationStyle.fromWire(json['style'] as String?),
        showOnHome: json['showOnHome'] as bool? ?? true,
        dismissible: json['dismissible'] as bool? ?? true,
        actionRoute: json['actionRoute'] as String?,
        priority: (json['priority'] as num?)?.toInt() ?? 0,
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
        expiresAt: (json['expiresAt'] as num?)?.toInt(),
        readAt: (json['readAt'] as num?)?.toInt(),
      );
}

/// The visual register of a card, as a closed vocabulary rather than a hex colour
/// from the server — the app owns its palette and its light/dark switch, and a
/// server-supplied colour would be wrong in one of the two themes.
enum NotificationStyle {
  brand,
  success,
  warning,
  danger,
  info,
  gold;

  /// Lenient: an unrecognised style from a newer server renders as [brand], never
  /// throws. Same rule `RuleField.fromWire` follows.
  static NotificationStyle fromWire(String? raw) {
    final wire = raw?.toLowerCase();
    for (final value in NotificationStyle.values) {
      if (value.name == wire) return value;
    }
    return NotificationStyle.brand;
  }
}

/// How many notifications one page of the history asks for. Mirrors the server's
/// own default; the screen holds a couple of screenfuls before it pages again.
const int kNotificationPageSize = 20;

/// `GET /notifications/feed` — the live home cards, plus how many of the user's
/// notifications have never been seen.
///
/// The count rides this response rather than an endpoint of its own because the
/// home screen already fetches the feed at splash, so the bell's badge costs no
/// request. It counts the user's *whole* history, not just what is on this feed: a
/// dismissed or expired row is off the deck but still unread until the list is
/// opened, and the badge has to agree with what that list will mark as new.
class NotificationFeedDto {
  const NotificationFeedDto({required this.items, this.unreadCount = 0});

  final List<AppNotification> items;
  final int unreadCount;

  /// Defaults the count to 0 when the key is absent, so a server that predates it
  /// renders exactly as before rather than showing a badge it cannot justify.
  factory NotificationFeedDto.fromJson(Map<String, dynamic> json) =>
      NotificationFeedDto(
        items: ((json['notifications'] as List<dynamic>?) ?? const [])
            .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
            .toList(),
        unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      );
}

/// One page of `GET /notifications/history`.
///
/// [hasMore] comes from the server rather than being inferred from
/// `items.length >= pageSize` the way the transactions list does it — the server
/// reads one row past the page to answer it, so it is exact at the boundary where
/// the inference guesses wrong and shows a spinner for a page that does not exist.
class NotificationHistoryDto {
  const NotificationHistoryDto({
    required this.items,
    required this.hasMore,
    this.unreadCount = 0,
  });

  final List<AppNotification> items;
  final bool hasMore;
  final int unreadCount;

  factory NotificationHistoryDto.fromJson(Map<String, dynamic> json) =>
      NotificationHistoryDto(
        items: ((json['notifications'] as List<dynamic>?) ?? const [])
            .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
            .toList(),
        hasMore: json['hasMore'] as bool? ?? false,
        unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      );
}
