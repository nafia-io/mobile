import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/theme.dart';
import '../../models/roundups.dart';
import '../../providers/roundups_provider.dart';
import '../animated_banner.dart';

const _kPrefsDismissedChargeAtKey = 'roundups_upcoming_banner_dismissed_charge_at';
const _kUpcomingWindowDays = 3;

/// True when a round-up charge is both scheduled to actually go through
/// (active, not skipped, at/above the minimum) and due within the next
/// [_kUpcomingWindowDays] days. Public (not underscore-prefixed) so it's
/// directly unit-testable without pumping a widget tree.
bool hasUpcomingRoundUpCharge(RoundUpsOverview overview) {
  if (!overview.hasSetup || overview.skipNextCharge) return false;
  if (overview.accumulatedTotalCents < overview.minimumTransferCents) return false;
  final chargeDate = overview.nextChargeDate?.toLocal();
  if (chargeDate == null) return false;
  final today = DateTime.now();
  final todayDate = DateTime(today.year, today.month, today.day);
  final chargeDateOnly = DateTime(chargeDate.year, chargeDate.month, chargeDate.day);
  final daysUntil = chargeDateOnly.difference(todayDate).inDays;
  return daysUntil >= 0 && daysUntil <= _kUpcomingWindowDays;
}

/// Home-screen banner surfacing an upcoming round-up charge. Fetches
/// independently of the rest of the home screen (via [roundUpsProvider], the
/// same source the Round Ups screen uses) so it never delays initial paint —
/// wrapped in the shared [AnimatedBanner], it simply isn't there until data
/// arrives, then fades and slides in — and dismissing it (the X) or the
/// underlying condition going false plays the same motion in reverse instead
/// of vanishing outright. Dismissing persists locally for that specific
/// charge cycle only: once [RoundUpsOverview.nextChargeAt] moves to the next
/// month, the stored dismissal no longer matches and the banner can show
/// again. Tapping anywhere else opens the Round Ups screen, where the user
/// can skip this charge or turn round-ups off entirely.
class UpcomingSadaqahBanner extends ConsumerStatefulWidget {
  const UpcomingSadaqahBanner({super.key});

  @override
  ConsumerState<UpcomingSadaqahBanner> createState() => _UpcomingSadaqahBannerState();
}

class _UpcomingSadaqahBannerState extends ConsumerState<UpcomingSadaqahBanner> {
  bool _dismissedLocally = false;
  bool _dismissalChecked = false;
  int? _dismissedChargeAt;

  @override
  void initState() {
    super.initState();
    _loadDismissedState();
  }

  Future<void> _loadDismissedState() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _dismissedChargeAt = prefs.getInt(_kPrefsDismissedChargeAtKey);
      _dismissalChecked = true;
    });
  }

  Future<void> _dismiss(int chargeAt) async {
    setState(() => _dismissedLocally = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kPrefsDismissedChargeAtKey, chargeAt);
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(roundUpsProvider).overview;
    final shouldShow = _dismissalChecked &&
        !_dismissedLocally &&
        overview != null &&
        hasUpcomingRoundUpCharge(overview) &&
        _dismissedChargeAt != overview.nextChargeAt;

    Widget? content;
    if (shouldShow) {
      content = _BannerCard(
        overview: overview,
        onDismiss: () => _dismiss(overview.nextChargeAt!),
        onTap: () => context.push('/insights/round-ups'),
      );
    }

    return AnimatedBanner(
      visible: shouldShow,
      // Only applied while actually rendering — a hidden banner stays truly
      // zero-height via AnimatedBanner's size collapse, so it never leaves a
      // gap between the sections above and below it on the home screen.
      margin: const EdgeInsets.only(bottom: 14),
      child: content,
    );
  }
}

class _BannerCard extends StatelessWidget {
  final RoundUpsOverview overview;
  final VoidCallback onDismiss;
  final VoidCallback onTap;

  const _BannerCard({required this.overview, required this.onDismiss, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final chargeDate = overview.nextChargeDate!;
    final dateLabel = _formatDate(chargeDate);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            // Same blue-gradient-plus-glow treatment as NetWorthCard — this
            // banner sits above Quick Actions now, so it needs to read as a
            // high-priority hero card, not another muted surface tile.
            gradient: NafiaGradients.brand,
            borderRadius: BorderRadius.circular(18),
            boxShadow: NafiaShadows.brandGlow(),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.currency_exchange_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${overview.accumulatedLabel} in sadaqah scheduled',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Charging on $dateLabel · Tap to manage',
                      style: const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 32,
                height: 32,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16, color: Colors.white70),
                  padding: EdgeInsets.zero,
                  onPressed: onDismiss,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDate(DateTime date) => DateFormat('MMM d').format(date);
}
