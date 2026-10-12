import '../providers/data_refresh.dart';
import '../widgets/currency_change_sheet.dart';
import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../config/theme.dart';
import '../models/subscription.dart';
import '../providers/subscription_provider.dart';
import '../widgets/top_toast.dart';
import '../widgets/currency_picker_sheet.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../widgets/confirmation_sheet.dart';
import '../services/name_prompt_service.dart';
import '../widgets/profile/name_sheet.dart';
import '../widgets/islamic_header_background.dart';
import '../widgets/navigation/header_back_button.dart';

import '../widgets/glass_card.dart';

/// Settings screen — also serves as the app's Profile screen, reached from
/// the Home header's profile icon (there's no separate nav-bar destination
/// for it). Styled after the Figma Make prototype's Profile tab
/// (DskZL9X87jMYG5Wzx0DsoE): a gradient identity header over grouped card
/// lists. Real functionality (theme, connected accounts, sign out, delete
/// account) sits alongside a couple of items that don't have a destination
/// yet and are presentational only.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  /// Set once this screen has decided whether to ask for a name, so a state
  /// change (the name arriving, say) can't re-run the decision.
  bool _askDecided = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybeAskForName(ref.read(authProvider).value),
    );
  }

  /// A password account starts with no name (registration asks only for email and
  /// password). The first time Profile opens without one, ask — once. A dismissal is
  /// an answer; tapping the name in the header is the way back. Skipped until the session has
  /// actually resolved, and re-tried when it does (see the `ref.listen` in build).
  Future<void> _maybeAskForName(AuthState? auth) async {
    if (_askDecided || !mounted || auth == null || !auth.isAuthenticated) {
      return;
    }
    final account = auth.userId ?? auth.email;
    if (account == null) return;
    _askDecided = true;
    final asked = await NamePromptService.hasBeenAsked(account);
    if (!mounted ||
        !shouldAskForName(displayName: auth.displayName, alreadyAsked: asked)) {
      return;
    }
    // Marked before showing: asked once, whatever happens next — including the app
    // being closed with the sheet open.
    await NamePromptService.markAsked(account);
    if (!mounted) return;
    await _editName(playful: true);
  }

  /// Opens the name sheet and says something kind about the outcome. [playful] is
  /// the first-time ask; tapping the header name uses the plain voice.
  Future<void> _editName({required bool playful}) async {
    final saved = await showNameSheet(
      context,
      playful: playful,
      initialName: ref.read(authProvider).value?.displayName,
      onSave: (name) => ref.read(authProvider.notifier).setDisplayName(name),
    );
    if (!mounted) return;
    if (saved != null) {
      showTopToast(context, message: 'Ahlan, ${saved.split(' ').first}!');
    } else if (playful) {
      showTopToast(
        context,
        message:
            'No rush! You can add your name anytime by tapping your name at the top.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AuthState>>(
      authProvider,
      (_, next) => _maybeAskForName(next.value),
    );
    final topPadding = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        body: CustomScrollView(
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _ProfileHeaderDelegate(
                topPadding: topPadding,
                onEditName: () => _editName(playful: false),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                child: Column(
                  children: [
                    _ProfileCardGroup(
                      iconColor: NafiaColors.brand,
                      items: [
                        _ProfileItemData(
                          icon: Icons.credit_card_outlined,
                          label: 'Connected Accounts',
                          subtitle: 'Link, view, or remove bank accounts',
                          onTap: () => context.push('/accounts'),
                        ),
                        _ProfileItemData(
                          icon: Icons.notifications_outlined,
                          label: 'Notifications',
                          subtitle: 'Bill reminders, zakat alerts',
                          onTap: () => context.push('/notification-settings'),
                        ),
                        const _ProfileItemData(
                          icon: Icons.shield_outlined,
                          label: 'Privacy & Security',
                          subtitle: 'Biometrics, 2FA',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _ProfileCardGroup(
                      iconColor: NafiaColors.gold,
                      items: [
                        _ProfileItemData(
                          icon: Icons.workspace_premium_rounded,
                          label: 'Subscription',
                          subtitle: 'Plan, renewal, cancel',
                          onTap: () => context.push('/settings/subscription'),
                        ),
                        _ProfileItemData(
                          icon: Icons.credit_card_rounded,
                          label: 'Payment methods',
                          subtitle:
                              'Cards for sadaqah & round-ups — not your subscription',
                          onTap: () =>
                              context.push('/settings/payment-methods'),
                        ),
                        _ProfileItemData(
                          icon: Icons.receipt_long_rounded,
                          label: 'Tax receipts',
                          subtitle: 'Download receipts for your tax return',
                          onTap: () => context.push('/tax-receipts'),
                        ),
                        _ProfileItemData(
                          icon: Icons.assignment_ind_outlined,
                          label: 'Receipt details',
                          subtitle: 'Your legal name & mailing address',
                          onTap: () => context.push('/donor-details'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _ProfileCardGroup(
                      iconColor: NafiaColors.brand,
                      items: [
                        _ProfileItemData(
                          icon: Icons.grid_view_rounded,
                          label: 'Categories',
                          subtitle: 'Rename, recolor, or add your own',
                          onTap: () => context.push('/categories'),
                        ),
                        _ProfileItemData(
                          icon: Icons.bolt_rounded,
                          label: 'Rules',
                          subtitle: 'Automate how transactions are sorted',
                          onTap: () => context.push('/rules'),
                        ),
                        _ProfileItemData(
                          icon: Icons.sell_outlined,
                          label: 'Tags',
                          subtitle: 'Label transactions for filtering',
                          onTap: () => context.push('/tags'),
                        ),
                        _ProfileItemData(
                          icon: Icons.currency_exchange_rounded,
                          label: 'Currency',
                          subtitle: ref.watch(primaryCurrencySupportedProvider)
                              ? 'Reporting currency for balances & insights'
                              : "We can't convert ${ref.watch(primaryCurrencyProvider)} — tap to choose another",
                          subtitleColor:
                              ref.watch(primaryCurrencySupportedProvider)
                              ? null
                              : context.nc.negative,
                          trailingValue: ref.watch(primaryCurrencyProvider),
                          onTap: () async {
                            final current = ref.read(primaryCurrencyProvider);
                            final picked = await showCurrencyPickerSheet(
                              context,
                              selected: current,
                              supported: ref.read(supportedCurrenciesProvider),
                            );
                            if (picked == null || picked == current) return;
                            try {
                              // Goal targets and budget limits are numbers the user
                              // typed, so switching currency has to ask what they
                              // should become rather than silently re-labelling them.
                              final preview =
                                  await ApiService.previewPrimaryCurrency(
                                    picked,
                                  );

                              var convert = false;
                              if (!preview.nothingToConvert) {
                                if (!context.mounted) return;
                                final choice = await showCurrencyChangeSheet(
                                  context,
                                  preview: preview,
                                );
                                // Dismissed — abandon the whole change rather than
                                // guessing which option they meant.
                                if (choice == null) return;
                                convert = choice;
                              }

                              await ref
                                  .read(authProvider.notifier)
                                  .setPrimaryCurrency(
                                    picked,
                                    convert: convert,
                                    expectedCurrentCurrency: preview.from,
                                  );
                              // Every money figure in the app is now denominated
                              // differently — including Deen/Amanah and round-ups,
                              // which no sync-driven refresh ever touches.
                              await ref
                                  .read(dataRefreshProvider.notifier)
                                  .refreshForCurrencyChange();
                            } on CurrencyChangedElsewhereException {
                              if (context.mounted) {
                                showTopToast(
                                  context,
                                  message:
                                      'Your currency was changed on another device. Try again.',
                                );
                              }
                            } catch (_) {
                              if (context.mounted) {
                                showTopToast(
                                  context,
                                  message:
                                      "Couldn't update your currency. Try again.",
                                );
                              }
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const _ProfileCardGroup(
                      iconColor: NafiaColors.gold,
                      items: [
                        _ProfileItemData(
                          icon: Icons.menu_book_outlined,
                          label: 'Islamic Finance Resources',
                          subtitle: 'Articles, fatwas, guides',
                        ),
                        _ProfileItemData(
                          icon: Icons.favorite_border_rounded,
                          label: 'Halal Investing Guide',
                          subtitle: 'Screened stocks & sukuk',
                        ),
                        _ProfileItemData(
                          icon: Icons.bolt_outlined,
                          label: 'Refer a Friend',
                          subtitle: 'Earn rewards for referrals',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _ProfileCardGroup(
                      iconColor: context.nc.negative,
                      items: [
                        _ProfileItemData(
                          icon: Icons.logout_rounded,
                          label: 'Sign Out',
                          subtitle: 'Sign out of your Nafia account',
                          onTap: () async {
                            final confirmed = await showConfirmationSheet(
                              context,
                              title: 'Sign Out',
                              body:
                                  "You'll be signed out of your Nafia account on this device.",
                              confirmLabel: 'Sign Out',
                            );
                            if (confirmed == true && context.mounted) {
                              await _runWithLoadingOverlay(
                                context,
                                ref.read(authProvider.notifier).logout(),
                              );
                              if (context.mounted) context.go('/login');
                            }
                          },
                        ),
                        _ProfileItemData(
                          icon: Icons.delete_forever_rounded,
                          label: 'Delete Account',
                          subtitle:
                              'Permanently delete your account and all data',
                          // A screen, not a dialog: what goes, why they are
                          // leaving, and a pause before the button unlocks.
                          onTap: () => context.push('/settings/delete-account'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const _ProfileFooter(),
                    // Guarantees enough scroll room for the header to reach
                    // full collapse through ordinary scrolling — see
                    // _ProfileHeader.collapseDelta's doc comment. Comfortably
                    // above that minimum so it isn't right on the edge.
                    const SizedBox(height: _ProfileHeader.collapseDelta + 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Blocks input with a non-dismissible spinner while [task] runs — sign-out
/// and delete-account both do multi-second network work (unregister push
/// device, revoke the Google session, delete-account API call), and without
/// this the "Sign Out" row has no feedback and can be tapped again mid-flight.
Future<T> _runWithLoadingOverlay<T>(
  BuildContext context,
  Future<T> task,
) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    return await task;
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Identity header
// ─────────────────────────────────────────────────────────────────────────────

/// Drives [_ProfileHeader]'s collapse directly off the CustomScrollView's own
/// sliver geometry — unlike a Column+Expanded header (whose shrinking box
/// grows the scrollable's viewport, which shrinks maxScrollExtent, which can
/// clamp the scroll position back mid-gesture and force the header back open
/// in a flicker loop), a pinned SliverPersistentHeader's shrinkOffset is
/// derived from the scroll position in one consistent pass, so there's no
/// feedback loop and no need for extra content to pad out the scroll range.
class _ProfileHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double topPadding;
  final VoidCallback onEditName;

  const _ProfileHeaderDelegate({
    required this.topPadding,
    required this.onEditName,
  });

  @override
  double get maxExtent => _ProfileHeader._expandedHeight + topPadding;

  @override
  double get minExtent => _ProfileHeader._collapsedHeight + topPadding;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final t = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    return _ProfileHeader(t: t, topPadding: topPadding, onEditName: onEditName);
  }

  @override
  bool shouldRebuild(covariant _ProfileHeaderDelegate oldDelegate) =>
      oldDelegate.topPadding != topPadding;
}

/// Collapses as the body scrolls (driven by [_ProfileHeaderDelegate]): the
/// avatar+name shrink and slide up from their own row into the back-button
/// row, while the "Profile" title and the secondary details (email,
/// subscription status badge) fade out — matching the collapsing pattern
/// used by [PageTabHeader] on Wallet/Insights/Deen.
class _ProfileHeader extends ConsumerWidget {
  final double t;
  final double topPadding;
  final VoidCallback onEditName;

  const _ProfileHeader({
    required this.t,
    required this.topPadding,
    required this.onEditName,
  });

  static const double _expandedHeight = 160;
  static const double _collapsedHeight = 58;
  // Scroll room needed below the header for it to reach full collapse
  // (shrinkOffset must reach this before `t` hits 1). See the matching
  // trailing SizedBox in SettingsScreen's body — content must exceed the
  // viewport by at least this much, or normal scrolling bottoms out before
  // the header finishes collapsing, and only a fling's momentary overshoot
  // past the resting scroll position (i.e. overscroll) ever reaches it.
  static const double collapseDelta = _expandedHeight - _collapsedHeight;
  static const double _expandedAvatarSize = 64;
  static const double _collapsedAvatarSize = 34;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref
        .watch(authProvider)
        .when(data: (s) => s, loading: () => null, error: (_, __) => null);
    final displayName = auth?.displayName?.trim();
    final hasName = displayName != null && displayName.isNotEmpty;
    final email = auth?.email;
    final avatarUrl = auth?.avatarUrl;
    // No name yet (password sign-ups start without one): a greeting that doubles
    // as the invitation to tap and give one. The pencil is there either way.
    final nameLabel = hasName ? displayName : 'Assalamu alaikum, friend';
    final initialSource = hasName ? displayName : (email ?? '');
    final initial = initialSource.isNotEmpty
        ? initialSource[0].toUpperCase()
        : '?';
    final showEmail = email != null && email != nameLabel;

    final contentHeight = lerpDouble(_expandedHeight, _collapsedHeight, t)!;
    final avatarSize = lerpDouble(
      _expandedAvatarSize,
      _collapsedAvatarSize,
      t,
    )!;
    final avatarFontSize = lerpDouble(24, 14, t)!;
    final initialText = Center(
      child: Text(
        initial,
        style: GoogleFonts.fraunces(
          fontSize: avatarFontSize,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
    final identityLeft = lerpDouble(20, 68, t)!;
    final identityTop = lerpDouble(68, 12, t)!;
    final identityGap = lerpDouble(16, 10, t)!;
    final nameFontSize = lerpDouble(18, 15, t)!;
    // Secondary details (email + badge) fade out over the first ~60% of the
    // collapse so they're fully gone before the avatar finishes sliding in
    // next to the back button, rather than crossing paths with it.
    final detailsFade = (1 - t / 0.6).clamp(0.0, 1.0);
    final titleFade = (1 - t / 0.7).clamp(0.0, 1.0);

    return IslamicHeaderBackground(
      child: Padding(
        padding: EdgeInsets.only(top: topPadding),
        child: SizedBox(
          height: contentHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 20,
                top: 12,
                child: HeaderBackButton(onTap: () => context.pop()),
              ),
              Positioned(
                left: 68,
                // Same top+height box as the back button (not a hand-picked
                // `top` guess) so Align below can center this against it —
                // matches how the original Row(crossAxisAlignment: center)
                // auto-centered the two before this became a Stack.
                top: 12,
                height: 36,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Opacity(
                    opacity: titleFade,
                    child: Text(
                      'Profile',
                      style: GoogleFonts.fraunces(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: identityLeft,
                top: identityTop,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: onEditName,
                      child: Container(
                        width: avatarSize,
                        height: avatarSize,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: NafiaColors.gold,
                          shape: BoxShape.circle,
                        ),
                        // The Google photo when we have one; the gold initial while
                        // it loads, if it fails, and for accounts with no picture.
                        child: avatarUrl == null
                            ? initialText
                            : ClipOval(
                                child: CachedNetworkImage(
                                  imageUrl: avatarUrl,
                                  width: avatarSize,
                                  height: avatarSize,
                                  fit: BoxFit.cover,
                                  fadeInDuration: const Duration(
                                    milliseconds: 150,
                                  ),
                                  placeholder: (_, __) => initialText,
                                  errorWidget: (_, __, ___) => initialText,
                                ),
                              ),
                      ),
                    ),
                    SizedBox(width: identityGap),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: onEditName,
                          behavior: HitTestBehavior.opaque,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.sizeOf(context).width -
                                  identityLeft -
                                  avatarSize -
                                  identityGap -
                                  20,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    nameLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: nameFontSize,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.edit_outlined,
                                  size: nameFontSize - 2,
                                  color: hasName
                                      ? Colors.white.withValues(alpha: 0.55)
                                      : NafiaColors.gold,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (detailsFade > 0.01) ...[
                          if (showEmail) ...[
                            const SizedBox(height: 2),
                            Opacity(
                              opacity: detailsFade,
                              child: Text(
                                email,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Opacity(
                            opacity: detailsFade,
                            child: _MembershipChip(
                              sub: ref.watch(subscriptionProvider),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Grouped card list (Connected Accounts / Notifications / ..., the
// resources group, and the Sign Out / Delete Account group)
//
// Appearance (theme) used to live here as its own card — it's now in the
// Home header's quick-settings sheet (widgets/home/quick_settings_sheet.dart)
// instead, reached from the tune icon rather than buried in Profile.
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileItemData {
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback? onTap;

  /// Shown right-aligned before the chevron (e.g. the current value of a setting).
  final String? trailingValue;

  /// Overrides the subtitle (and trailing value) colour — e.g. a warning state.
  final Color? subtitleColor;

  const _ProfileItemData({
    required this.icon,
    required this.label,
    required this.subtitle,
    this.onTap,
    this.trailingValue,
    this.subtitleColor,
  });
}

class _ProfileCardGroup extends StatelessWidget {
  final Color iconColor;
  final List<_ProfileItemData> items;

  const _ProfileCardGroup({required this.iconColor, required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: glassSurfaceDecoration(context, radius: 16),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            _ProfileItem(data: items[i], iconColor: iconColor),
            if (i < items.length - 1)
              Divider(height: 1, indent: 68, color: context.nc.borderLight),
          ],
        ],
      ),
    );
  }
}

class _ProfileItem extends StatelessWidget {
  final _ProfileItemData data;
  final Color iconColor;

  const _ProfileItem({required this.data, required this.iconColor});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap:
            data.onTap ??
            () {}, // presentational only unless a destination exists
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.nc.muted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(data.icon, size: 16, color: iconColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      data.subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: data.subtitleColor ?? context.nc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (data.trailingValue != null) ...[
                // Capped: a long value (a full name) must not squeeze the label out.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    data.trailingValue!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: data.subtitleColor ?? context.nc.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Icon(
                Icons.chevron_right_rounded,
                size: 14,
                color: context.nc.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Footer plaque
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileFooter extends StatelessWidget {
  const _ProfileFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            'nafia · v1.0.0 · Made with intention',
            style: TextStyle(fontSize: 11, color: context.nc.textSecondary),
          ),
          const SizedBox(height: 3),
          Text(
            'وَمَا تُنفِقُوا مِن خَيْرٍ فَلِأَنفُسِكُمْ',
            style: NafiaArabicText.style(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: context.nc.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Replaces the old hardcoded "Premium Member" star. Nafia has no free tier
/// and no premium upsell — every account is either subscribed or read-only —
/// so this reads the real subscription state rather than naming a plan tier.
class _MembershipChip extends StatelessWidget {
  const _MembershipChip({required this.sub});

  final SubscriptionState sub;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final (label, gold) = switch (sub.status) {
      SubscriptionStatus.trialing => (
        () {
          final d = sub.remainingAt(now)?.inDays;
          return d == null ? 'Trial' : 'Trial · $d days left';
        }(),
        true,
      ),
      SubscriptionStatus.active => ('Subscribed', true),
      SubscriptionStatus.pastDue => ('Payment failed', false),
      SubscriptionStatus.canceled => ('Cancelling', true),
      _ => ('Not subscribed', false),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          gold ? Icons.star_rounded : Icons.lock_open_rounded,
          size: 14,
          color: gold ? NafiaColors.gold : Colors.white70,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: gold ? NafiaColors.gold : Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
