import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/theme.dart';
import '../models/subscription.dart';
import '../providers/subscription_provider.dart';
import '../utils/currency_format.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/fetch_error.dart';
import '../widgets/glass_card.dart';
import '../widgets/grouped_card.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/top_toast.dart';

/// Nafia has no free tier and no "premium" upsell within the app — every
/// account either has an active subscription or is read-only, so this screen
/// is a plan/billing manager, not a paywall. Subscriptions are purchased and
/// billed exclusively through the platform's app store (never our own saved
/// cards — see `payment_methods_screen.dart`, which is for sadaqah/round-up
/// donations only), so nothing here ever links into that screen.
String get _storeName => Platform.isIOS ? 'the App Store' : 'Google Play';
IconData get _storeIcon =>
    Platform.isIOS ? Icons.apple_rounded : Icons.shop_rounded;

class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(subscriptionProvider.notifier).refresh());
  }

  Future<void> _resubscribe() async {
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionProvider.notifier).purchase();
      if (mounted)
        showTopToast(
          context,
          message: 'Welcome back — your subscription is active.',
        );
    } catch (_) {
      if (mounted)
        showTopToast(
          context,
          message: 'Could not start your subscription. Try again.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await showConfirmationSheet(
      context,
      title: 'Cancel subscription?',
      body:
          'You keep full access until the end of your current period. '
          'After that Nafia becomes read-only until you resubscribe.',
      confirmLabel: 'Cancel subscription',
      destructive: true,
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionProvider.notifier).cancel();
    } catch (_) {
      if (mounted)
        showTopToast(context, message: 'Could not cancel. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retryPayment() async {
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionProvider.notifier).retryPayment();
    } catch (_) {
      if (mounted)
        showTopToast(
          context,
          message: 'Retry failed. Check your payment method in $_storeName.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _dateLabel(DateTime? d) {
    if (d == null) return '';
    final local = d.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    final sub = ref.watch(subscriptionProvider);
    final nc = context.nc;

    Widget body;
    if (sub.error != null && sub.unknown) {
      body = Center(
        child: FetchErrorState(
          onRetry: () => ref.read(subscriptionProvider.notifier).refresh(),
        ),
      );
    } else {
      final now = DateTime.now().toUtc();
      final entitled = sub.entitledAt(now);
      // The generic offering price is only meaningful context when there's
      // nothing to subscribe *to* yet — an already-active subscriber may be
      // on a promo/grandfathered price the store never tells us, so we never
      // show it as "your price" once entitled.
      final offering = entitled ? null : ref.watch(offeringProvider).value;

      body = ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          _SubscriptionHero(
            status: sub.status,
            entitled: entitled,
            periodEndLabel: _dateLabel(sub.currentPeriodEnd),
            trialEndLabel: sub.inTrialAt(now) ? _dateLabel(sub.trialEnd) : null,
            offering: offering,
          ),
          if (sub.billingIssue) ...[
            const SizedBox(height: 16),
            _BillingIssueCard(onRetry: _busy ? null : _retryPayment),
          ],
          const SizedBox(height: 20),
          _PlanDetailsCard(
            status: sub.status,
            entitled: entitled,
            periodEndLabel: _dateLabel(sub.currentPeriodEnd),
            trialEndLabel: sub.inTrialAt(now) ? _dateLabel(sub.trialEnd) : null,
            cancelAtPeriodEnd: sub.cancelAtPeriodEnd,
            offering: offering,
          ),
          const SizedBox(height: 16),
          const _BenefitsCard(),
          const SizedBox(height: 24),
          if (entitled && !sub.cancelAtPeriodEnd)
            OutlinedButton(
              onPressed: _busy ? null : _cancel,
              child: const Text('Cancel subscription'),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _busy ? null : _resubscribe,
                style: ElevatedButton.styleFrom(
                  backgroundColor: NafiaColors.brand,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        sub.cancelAtPeriodEnd
                            ? 'Resume subscription'
                            : 'Resubscribe',
                      ),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(_storeIcon, size: 14, color: nc.textMuted),
              const SizedBox(width: 6),
              Text(
                'Billed through $_storeName',
                style: TextStyle(color: nc.textMuted, fontSize: 12),
              ),
            ],
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: nc.scaffold,
      appBar: const NafiaAppBar(title: 'Subscription'),
      body: body,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _SubscriptionHero extends StatelessWidget {
  const _SubscriptionHero({
    required this.status,
    required this.entitled,
    required this.periodEndLabel,
    required this.trialEndLabel,
    required this.offering,
  });

  final SubscriptionStatus status;
  final bool entitled;
  final String periodEndLabel;
  final String? trialEndLabel;
  final Offering? offering;

  String _priceSubtitle() {
    if (offering == null) {
      return status == SubscriptionStatus.expired
          ? 'Resubscribe to make changes again'
          : 'Subscribe to unlock everything';
    }
    final price = formatAmount(offering!.priceCents / 100, offering!.currency);
    final trial = offering!.trialEnabled
        ? ' · ${offering!.trialDays}-day free trial'
        : '';
    return '$price / month$trial';
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;

    final (icon, badgeLabel, headline) = switch (status) {
      SubscriptionStatus.trialing => (
        Icons.hourglass_top_rounded,
        'FREE TRIAL',
        'Your trial is active',
      ),
      SubscriptionStatus.active => (
        Icons.check_circle_rounded,
        'ACTIVE',
        'You\'re subscribed',
      ),
      SubscriptionStatus.pastDue => (
        Icons.error_outline_rounded,
        'ACTION NEEDED',
        'Payment failed',
      ),
      SubscriptionStatus.canceled => (
        Icons.event_busy_rounded,
        'ENDING',
        'Subscription cancelled',
      ),
      SubscriptionStatus.expired => (
        Icons.lock_outline_rounded,
        'EXPIRED',
        'Not subscribed',
      ),
      SubscriptionStatus.none => (
        Icons.lock_outline_rounded,
        'INACTIVE',
        'Not subscribed',
      ),
    };

    final subtitle = switch (status) {
      SubscriptionStatus.trialing =>
        trialEndLabel == null
            ? 'Enjoy full access during your trial'
            : 'Trial ends $trialEndLabel',
      SubscriptionStatus.active => 'Renews $periodEndLabel',
      SubscriptionStatus.pastDue => 'Access continues until $periodEndLabel',
      SubscriptionStatus.canceled => 'Access ends $periodEndLabel',
      SubscriptionStatus.expired || SubscriptionStatus.none => _priceSubtitle(),
    };

    // The full brand gradient reads as "all is well" — reserved for the
    // states that actually are (active/trialing). A billing problem, a
    // cancellation already in motion, or a lapsed subscription all get a
    // calmer, neutral card instead, so the gradient itself never
    // contradicts the badge sitting on it.
    final bright =
        status == SubscriptionStatus.active ||
        status == SubscriptionStatus.trialing;

    final (badgeBg, badgeFg) = switch (status) {
      SubscriptionStatus.active || SubscriptionStatus.trialing => (
        nc.positive.withValues(alpha: 0.16),
        nc.positive,
      ),
      SubscriptionStatus.pastDue => (
        nc.warning.withValues(alpha: 0.16),
        nc.warning,
      ),
      SubscriptionStatus.canceled => (nc.surface, nc.textSecondary),
      SubscriptionStatus.expired ||
      SubscriptionStatus.none => (nc.surface, nc.textMuted),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: bright
          ? BoxDecoration(
              gradient: NafiaGradients.brand,
              borderRadius: BorderRadius.circular(20),
              boxShadow: NafiaShadows.brandGlow(),
            )
          : glassSurfaceDecoration(
              context,
              radius: 20,
              base: entitled ? nc.surface : nc.muted,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bright
                      ? Colors.white.withValues(alpha: 0.18)
                      : (entitled
                            ? NafiaColors.brand.withValues(alpha: 0.10)
                            : nc.surface),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: bright
                      ? Colors.white
                      : (entitled ? NafiaColors.brand : nc.textMuted),
                ),
              ),
              const Spacer(),
              _Badge(
                label: badgeLabel,
                background: badgeBg,
                foreground: badgeFg,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            headline,
            style: TextStyle(
              color: bright ? Colors.white : nc.textPrimary,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              color: bright
                  ? Colors.white.withValues(alpha: 0.82)
                  : nc.textSecondary,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanDetailsCard extends StatelessWidget {
  const _PlanDetailsCard({
    required this.status,
    required this.entitled,
    required this.periodEndLabel,
    required this.trialEndLabel,
    required this.cancelAtPeriodEnd,
    required this.offering,
  });

  final SubscriptionStatus status;
  final bool entitled;
  final String periodEndLabel;
  final String? trialEndLabel;
  final bool cancelAtPeriodEnd;
  final Offering? offering;

  String get _statusLabel => switch (status) {
    SubscriptionStatus.trialing => 'Free trial',
    SubscriptionStatus.active => 'Active',
    SubscriptionStatus.pastDue => 'Payment failed',
    SubscriptionStatus.canceled => 'Cancelling',
    SubscriptionStatus.expired => 'Expired',
    SubscriptionStatus.none => 'Not subscribed',
  };

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    TextStyle valueStyle() => TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: nc.textPrimary,
    );

    final rows = <Widget>[
      GroupedActionRow(
        icon: Icons.verified_outlined,
        iconColor: NafiaColors.brand,
        title: 'Status',
        trailing: Text(_statusLabel, style: valueStyle()),
      ),
    ];

    if (entitled) {
      final dateTitle = switch (status) {
        SubscriptionStatus.trialing => 'Trial ends',
        SubscriptionStatus.pastDue => 'Access until',
        SubscriptionStatus.canceled => 'Access ends',
        _ => 'Renews',
      };
      final dateValue = status == SubscriptionStatus.trialing
          ? (trialEndLabel ?? periodEndLabel)
          : periodEndLabel;
      rows.add(
        GroupedActionRow(
          icon: Icons.event_outlined,
          iconColor: NafiaColors.brand,
          title: dateTitle,
          trailing: Text(dateValue, style: valueStyle()),
        ),
      );
      rows.add(
        GroupedActionRow(
          icon: Icons.autorenew_rounded,
          iconColor: NafiaColors.brand,
          title: 'Auto-renew',
          trailing: Text(cancelAtPeriodEnd ? 'Off' : 'On', style: valueStyle()),
        ),
      );
    } else if (offering != null) {
      rows.add(
        GroupedActionRow(
          icon: Icons.calendar_view_month_rounded,
          iconColor: NafiaColors.brand,
          title: 'Plan',
          trailing: Text('Monthly', style: valueStyle()),
        ),
      );
      rows.add(
        GroupedActionRow(
          icon: Icons.sell_outlined,
          iconColor: NafiaColors.brand,
          title: 'Price',
          trailing: Text(
            '${formatAmount(offering!.priceCents / 100, offering!.currency)} / mo',
            style: valueStyle(),
          ),
        ),
      );
      if (offering!.trialEnabled) {
        rows.add(
          GroupedActionRow(
            icon: Icons.hourglass_top_rounded,
            iconColor: NafiaColors.brand,
            title: 'Free trial',
            trailing: Text('${offering!.trialDays} days', style: valueStyle()),
          ),
        );
      }
    }

    return GroupedCard(children: rows);
  }
}

class _BenefitsCard extends StatelessWidget {
  const _BenefitsCard();

  static const _benefits = [
    (Icons.account_balance_outlined, 'Unlimited bank connections'),
    (Icons.bolt_rounded, 'Automatic categorization & rules'),
    (Icons.savings_outlined, 'Budgets, goals & round-ups'),
    (Icons.insights_rounded, 'Spending insights & reports'),
    (Icons.volunteer_activism_rounded, 'Sadaqah & zakat tools'),
  ];

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            'WHAT\'S INCLUDED',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: nc.textMuted,
            ),
          ),
        ),
        GroupedCard(
          children: [
            for (final (icon, label) in _benefits)
              GroupedActionRow(
                icon: icon,
                iconColor: NafiaColors.brand,
                title: label,
                trailing: Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: nc.positive,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _BillingIssueCard extends StatelessWidget {
  const _BillingIssueCard({required this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: nc.warningSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: nc.warning.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 16, color: nc.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'We couldn\'t process your renewal',
                  style: TextStyle(
                    color: nc.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'This is billed through $_storeName — check your payment method there, then retry.',
            style: TextStyle(color: nc.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
            child: const Text('Retry now'),
          ),
        ],
      ),
    );
  }
}
