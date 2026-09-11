import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/subscription.dart';
import '../providers/subscription_provider.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/fetch_error.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/top_toast.dart';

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
      if (mounted) showTopToast(context, message: 'Welcome back — your subscription is active.');
    } catch (_) {
      if (mounted) showTopToast(context, message: 'Could not start your subscription. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await showConfirmationSheet(
      context,
      title: 'Cancel subscription?',
      body: 'You keep full access until the end of your current period. '
          'After that Nafia becomes read-only until you resubscribe.',
      confirmLabel: 'Cancel subscription',
      destructive: true,
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionProvider.notifier).cancel();
    } catch (_) {
      if (mounted) showTopToast(context, message: 'Could not cancel. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retryPayment() async {
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionProvider.notifier).retryPayment();
    } catch (_) {
      if (mounted) showTopToast(context, message: 'Retry failed. Update your payment method and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _dateLabel(DateTime? d) {
    if (d == null) return '';
    final local = d.toLocal();
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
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
      body = ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          _PlanCard(
            status: sub.status,
            entitled: entitled,
            periodEndLabel: _dateLabel(sub.currentPeriodEnd),
            trialEndLabel: sub.inTrialAt(now) ? _dateLabel(sub.trialEnd) : null,
            cancelAtPeriodEnd: sub.cancelAtPeriodEnd,
          ),
          if (sub.billingIssue) ...[
            const SizedBox(height: 16),
            _BillingIssueCard(
              onUpdate: () {
                final url = sub.paymentManagementUrl;
                if (url != null) {
                  // A store-managed card: the app can't change it in place.
                  showTopToast(context, message: 'Manage your payment method in your app store settings.');
                } else {
                  context.push('/settings/payment-methods');
                }
              },
              onRetry: _busy ? null : _retryPayment,
            ),
          ],
          const SizedBox(height: 20),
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
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                      )
                    : Text(sub.cancelAtPeriodEnd ? 'Resume subscription' : 'Resubscribe'),
              ),
            ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () => context.push('/settings/payment-methods'),
              style: TextButton.styleFrom(foregroundColor: nc.textSecondary),
              child: const Text('Payment methods'),
            ),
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

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.status,
    required this.entitled,
    required this.periodEndLabel,
    required this.trialEndLabel,
    required this.cancelAtPeriodEnd,
  });

  final SubscriptionStatus status;
  final bool entitled;
  final String periodEndLabel;
  final String? trialEndLabel;
  final bool cancelAtPeriodEnd;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final (headline, sub) = switch (status) {
      SubscriptionStatus.trialing => (
          'Free trial',
          trialEndLabel == null ? 'Trial active' : 'Trial ends $trialEndLabel'
        ),
      SubscriptionStatus.active => ('Premium', 'Renews $periodEndLabel'),
      SubscriptionStatus.pastDue => ('Payment failed', 'Access continues until $periodEndLabel'),
      SubscriptionStatus.canceled => ('Cancelled', 'Access ends $periodEndLabel'),
      SubscriptionStatus.expired => ('Not subscribed', 'Resubscribe to make changes'),
      SubscriptionStatus.none => ('Free', 'Subscribe to unlock everything'),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: nc.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                entitled ? Icons.workspace_premium_rounded : Icons.lock_outline_rounded,
                color: entitled ? NafiaColors.gold : nc.textMuted,
                size: 22,
              ),
              const SizedBox(width: 8),
              Text(
                headline,
                style: TextStyle(
                  color: nc.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(sub, style: TextStyle(color: nc.textSecondary, fontSize: 13)),
        ],
      ),
    );
  }
}

class _BillingIssueCard extends StatelessWidget {
  const _BillingIssueCard({required this.onUpdate, required this.onRetry});

  final VoidCallback onUpdate;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: nc.negativeSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: NafiaColors.negative.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'We couldn\'t process your renewal',
            style: TextStyle(color: nc.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Update your payment method to keep Nafia running.',
            style: TextStyle(color: nc.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onUpdate,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
                  child: const Text('Update payment method'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
                child: const Text('Retry now'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
