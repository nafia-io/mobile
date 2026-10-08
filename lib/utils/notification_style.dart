import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/app_notification.dart';

/// How a [NotificationStyle] paints.
///
/// The server names a *register* ("this went well", "this needs you") and the app
/// owns what that looks like. A server-supplied colour would be wrong in one of
/// the two themes and could never be restyled without a deploy; a named register
/// costs one lookup here and stays right in both.
///
/// **Tinted surface + accent, not a saturated slab.** These cards sit directly
/// under the home hero, which is already a full-bleed brand gradient. Painting
/// each notification as its own saturated gradient — which is what this used to
/// do — put two or three competing blocks of colour in the top third of the
/// screen and made a deck of them read as a rendering fault rather than as depth.
/// A tinted surface rather than a saturated slab reads as part of the app's own
/// voice instead of shouting over the header. (Notifications keep the tint because
/// they are a *status* the app raises; [DismissibleInfoBanner], which started from
/// the same treatment, has since moved to the plain card surface.)
class NotificationPalette {
  const NotificationPalette({required this.accent, required this.surface});

  /// Icon, icon plate and hairline border. The only saturated colour on the card.
  final Color accent;

  /// The card's tinted background — a `context.nc.*` token, so it is already
  /// correct in dark mode.
  final Color surface;

  /// The plate behind the icon: the accent at low alpha, so it reads on the
  /// card's own tint rather than against white.
  Color get iconPlate => accent.withValues(alpha: 0.14);

  Color get border => accent.withValues(alpha: 0.22);

  /// Title and body take the theme's own text colours, not white — the card is a
  /// light tint now, and white-on-tint was only legible on the old saturated fill.
  Color onSurface(BuildContext context) => context.nc.textPrimary;

  /// `textSecondary`, never `textMuted`: the tints these sit on are light enough
  /// (brandLight is a near-white pale blue) that muted reads as barely legible —
  /// the same call [DismissibleInfoBanner] documents.
  Color onSurfaceMuted(BuildContext context) => context.nc.textSecondary;
}

NotificationPalette paletteFor(NotificationStyle style, BuildContext context) {
  switch (style) {
    case NotificationStyle.brand:
      return NotificationPalette(
        accent: NafiaColors.brand,
        surface: context.nc.brandLight,
      );
    case NotificationStyle.success:
      return NotificationPalette(
        accent: context.nc.positive,
        surface: context.nc.positiveSurface,
      );
    case NotificationStyle.danger:
      return NotificationPalette(
        accent: context.nc.negative,
        surface: context.nc.negativeSurface,
      );
    case NotificationStyle.warning:
      return NotificationPalette(
        accent: context.nc.warning,
        surface: context.nc.warningSurface,
      );
    case NotificationStyle.gold:
      return NotificationPalette(
        accent: NafiaColors.gold,
        surface: context.nc.goldLight,
      );
    case NotificationStyle.info:
      // Neutral by design — "info" is the register with no status attached, so it
      // borrows the app's plain muted surface rather than inventing a sixth hue.
      return NotificationPalette(
        accent: context.nc.textSecondary,
        surface: context.nc.muted,
      );
  }
}

/// Slug → glyph, on exactly the same terms as `kCategoryIcons`: the server stores
/// a slug and validates only its *format*, never that this build has an icon for
/// it. An unknown slug falls back rather than rendering blank, so the server can
/// name something a shipped app has never heard of.
const kDefaultNotificationIcon = Icons.notifications_rounded;

const Map<String, IconData> kNotificationIcons = {
  'currency_exchange': Icons.currency_exchange_rounded,
  'volunteer_activism': Icons.volunteer_activism_rounded,
  'error_outline': Icons.error_outline_rounded,
  'check_circle': Icons.check_circle_outline_rounded,
  'info': Icons.info_outline_rounded,
  'warning': Icons.warning_amber_rounded,
  'savings': Icons.savings_rounded,
  'payments': Icons.payments_rounded,
  'flag': Icons.flag_rounded,
  'account_balance': Icons.account_balance_rounded,
  'receipt_long': Icons.receipt_long_rounded,
  'trending_up': Icons.trending_up_rounded,
  'schedule': Icons.schedule_rounded,
  'link_off': Icons.link_off_rounded,
  'mosque': Icons.mosque_rounded,
  'celebration': Icons.celebration_rounded,
  // Goal moments (GoalNotifications on the server): a plan that changed, a date coming up.
  'event_repeat': Icons.event_repeat_rounded,
  'event': Icons.event_rounded,
};

IconData notificationIconFor(String slug) =>
    kNotificationIcons[slug] ?? kDefaultNotificationIcon;
