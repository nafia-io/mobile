import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/theme.dart';
import '../../models/roundups.dart';
import '../../providers/roundups_provider.dart';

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
/// no skeleton, it simply isn't there until data arrives, then fades and
/// slides in. Dismissing it (the X) persists locally for that specific
/// charge cycle only: once [RoundUpsOverview.nextChargeAt] moves to the next
/// month, the stored dismissal no longer matches and the banner can show
/// again. Tapping anywhere else opens the Round Ups screen, where the user
/// can skip this charge or turn round-ups off entirely.
class UpcomingSadaqahBanner extends ConsumerStatefulWidget {
  const UpcomingSadaqahBanner({super.key});

  @override
  ConsumerState<UpcomingSadaqahBanner> createState() => _UpcomingSadaqahBannerState();
}

class _UpcomingSadaqahBannerState extends ConsumerState<UpcomingSadaqahBanner> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  bool _dismissedLocally = false;
  bool _dismissalChecked = false;
  int? _dismissedChargeAt;
  bool _hasStartedEntrance = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, -0.08), end: Offset.zero)
        .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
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
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(roundUpsProvider).overview;

    if (!_dismissalChecked || _dismissedLocally || overview == null) return const SizedBox.shrink();
    if (!hasUpcomingRoundUpCharge(overview)) return const SizedBox.shrink();
    final chargeAt = overview.nextChargeAt!;
    if (_dismissedChargeAt == chargeAt) return const SizedBox.shrink();

    if (!_hasStartedEntrance) {
      _hasStartedEntrance = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.forward();
      });
    }

    return Padding(
      // Only applied when actually rendering — a hidden banner (SizedBox.shrink
      // above) stays truly zero-height, so it never leaves a gap between the
      // sections above and below it on the home screen.
      padding: const EdgeInsets.only(top: 24),
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: _BannerCard(
            overview: overview,
            onDismiss: () => _dismiss(chargeAt),
            onTap: () => context.push('/insights/round-ups'),
          ),
        ),
      ),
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
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: BoxDecoration(
            color: context.nc.surface,
            borderRadius: BorderRadius.circular(18),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.currency_exchange_rounded, color: Color(0xFF047857), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${overview.accumulatedLabel} in sadaqah scheduled',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Charging on $dateLabel · Tap to manage',
                      style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 32,
                height: 32,
                child: IconButton(
                  icon: Icon(Icons.close_rounded, size: 16, color: context.nc.textMuted),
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
