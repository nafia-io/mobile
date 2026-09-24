import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/app_notification.dart';
import '../../utils/notification_route.dart';
import '../../utils/notification_style.dart';

import '../glass_card.dart';
import '../pressable_scale.dart';

/// One row of the notifications list.
///
/// Follows the same elevated-card recipe as [WalletTransactionCard] — soft
/// shadow, 16px rounded corners, a 40px icon plate — rather than a flat
/// `Material` row: this list reads as a feed of discrete events (an
/// anniversary, a charge, a schedule change), which is exactly what that
/// card treatment already means everywhere else in the app. The style
/// register stays confined to the icon plate rather than a tinted card
/// background: twenty rows each painting their own tint would read as a
/// pile of banners rather than a list.
///
/// Unread is a badge on the icon, not a mark on the text. The time sits
/// beside the title, not on a trailing line of its own — a timestamp with
/// nothing to its right just reads as an abandoned label.
///
/// That time is a **clock time** ("3:42 PM"), not a relative "Yesterday" /
/// "Sep 5": the list groups rows under a day header now, so a relative-day
/// label here would just parrot the header it sits under. The header carries
/// the day; the row carries where in the day it landed.
class NotificationListTile extends StatelessWidget {
  const NotificationListTile({
    super.key,
    required this.notification,
    this.unseen = false,
  });

  final AppNotification notification;

  /// Whether this row was unread when the screen was opened.
  ///
  /// Passed in rather than read off [AppNotification.isUnread], because opening the
  /// screen marks everything read — reading it live would blank every badge the
  /// moment that call landed, which is exactly when the user is looking at them.
  final bool unseen;

  @override
  Widget build(BuildContext context) {
    final palette = paletteFor(notification.style, context);
    // Checked before it is offered, not after it is tapped: a row pointing at a
    // screen this build does not have would otherwise push the user onto go_router's
    // error page — a dead end with no way back. Same rule the deck's cards follow.
    final tappable = isNavigableRoute(
      GoRouter.of(context),
      notification.actionRoute,
    );

    // PressableScale rather than a bare GestureDetector — the same sink-and-
    // spring press feedback every other tappable card/row in the app gives on
    // tap (see widgets/pressable_scale.dart), instead of this row being the
    // one silent tap target in the list.
    return PressableScale(
      onTap: tappable
          ? () => openNotificationRoute(
              context,
              notification.actionRoute,
              notificationId: notification.id,
            )
          : null,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: glassSurfaceDecoration(context, radius: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _IconWithBadge(
              icon: notificationIconFor(notification.icon),
              palette: palette,
              showBadge: unseen,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    // Top-aligned rather than centered: the title has no line
                    // cap now (full text, not a 1-line ellipsis), so a long
                    // title wraps to two-plus lines and a vertically-centered
                    // time would drift away from the title's own first line.
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          notification.title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: context.nc.textPrimary,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        DateFormat('h:mm a').format(
                          DateTime.fromMillisecondsSinceEpoch(
                            notification.createdAt,
                          ),
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    notification.listText,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: context.nc.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The icon plate, with the unread signal as a small badge on its corner
/// rather than competing with the title text for attention — the same
/// "dot on the avatar" language a badge count uses on the home bell, just
/// unlabelled here since there's nothing to count on a single row.
class _IconWithBadge extends StatelessWidget {
  const _IconWithBadge({
    required this.icon,
    required this.palette,
    required this.showBadge,
  });

  final IconData icon;
  final NotificationPalette palette;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.iconPlate,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: palette.accent, size: 19),
          ),
          if (showBadge)
            Positioned(
              top: -2,
              right: -2,
              child: Container(
                key: const ValueKey('notification-unread-dot'),
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: NafiaColors.brand,
                  shape: BoxShape.circle,
                  // A ring in the card's own background is what makes the badge
                  // read as sitting *on* the icon rather than merging into it —
                  // the same reason the header's unread badge rings itself in
                  // the header's ink instead of butting straight against it.
                  border: Border.all(color: context.nc.surface, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
