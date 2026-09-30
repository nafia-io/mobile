import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../utils/currency_format.dart';
import '../../config/theme.dart';
import '../../models/recurring_stream.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/recurring_provider.dart';
import '../../services/api_service.dart' show RecurringReady, RecurringSyncing;
import '../fetch_error.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import 'connect_account_placeholder.dart';

import '../glass_card.dart';

class RecurringTab extends ConsumerWidget {
  final AccountsState accountsState;

  const RecurringTab({super.key, required this.accountsState});

  static const _avatarColors = [
    Color(0xFF1D4ED8),
    Color(0xFF059669),
    Color(0xFF7C3AED),
    Color(0xFFEA580C),
    Color(0xFF0284C7),
    Color(0xFF0D9488),
    Color(0xFFDC2626),
    Color(0xFFC4962A),
  ];

  static Color _avatarColor(String name) =>
      _avatarColors[name.hashCode.abs() % _avatarColors.length];

  static String _avatarInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}';
    if (name.length >= 2) return name.substring(0, 2);
    return name.isNotEmpty ? name[0] : '?';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (accountsConfirmedEmpty(accountsState)) {
      return const ConnectAccountPlaceholder(
        message:
            'Link a bank account in Wallet to see your recurring '
            'subscriptions here.',
      );
    }

    final streamsAsync = ref.watch(recurringStreamsProvider);
    final categoryNames = ref.watch(categoryNamesProvider);

    return streamsAsync.when(
      loading: () => const _RecurringSkeleton(),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: FetchErrorState(
            title: 'Could not load recurring data.',
            onRetry: () => ref.invalidate(recurringStreamsProvider),
          ),
        ),
      ),
      data: (fetch) {
        if (fetch is RecurringSyncing<RecurringStreamsDto>) {
          return _SyncingSubscriptions(
            onRetry: () => ref.invalidate(recurringStreamsProvider),
          );
        }
        final dto = (fetch as RecurringReady<RecurringStreamsDto>).data;
        final active =
            dto.outflowStreams
                .where((s) => s.isActive && s.status != 'TOMBSTONED')
                .toList()
              ..sort((a, b) => b.lastAmount.compareTo(a.lastAmount));

        return ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            20,
            16,
            context.navBarClearance + 20,
          ),
          children: [
            _SummaryCard(
              totalMonthlyOutflow: dto.totalMonthlyOutflow,
              currencyCode: dto.currency,
              incomplete: dto.totalOutflowIncomplete,
            ),
            const SizedBox(height: 20),
            if (active.isEmpty)
              _EmptySubscriptions()
            else ...[
              _SectionLabel('Active Subscriptions'),
              const SizedBox(height: 10),
              ...active.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _SubscriptionTile(
                    stream: s,
                    avatarColor: _avatarColor(s.merchantName),
                    initials: _avatarInitials(s.merchantName),
                    categoryLabel: s.category != null
                        ? (categoryNames[s.category] ?? s.frequencyLabel)
                        : s.frequencyLabel,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

// ── Skeleton ──────────────────────────────────────────────────────────────────

class _RecurringSkeleton extends StatefulWidget {
  const _RecurringSkeleton();

  @override
  State<_RecurringSkeleton> createState() => _RecurringSkeletonState();
}

class _RecurringSkeletonState extends State<_RecurringSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.3,
      end: 0.7,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _box(double w, double h, {double radius = 8}) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: context.nc.borderLight,
      borderRadius: BorderRadius.circular(radius),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              16,
              20,
              16,
              context.navBarClearance + 20,
            ),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  color: context.nc.brandLight,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _box(130, 12),
                          const SizedBox(height: 8),
                          _box(90, 22, radius: 6),
                        ],
                      ),
                    ),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: context.nc.brandAccent.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _box(120, 11),
              const SizedBox(height: 12),
              for (int i = 0; i < 5; i++) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  decoration: glassSurfaceDecoration(context, radius: 16),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _box(i.isEven ? 100.0 : 80.0, 13),
                            const SizedBox(height: 6),
                            _box(60, 10),
                          ],
                        ),
                      ),
                      _box(50, 13),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Summary card ──────────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.totalMonthlyOutflow,
    this.currencyCode,
    this.incomplete = false,
  });

  final double totalMonthlyOutflow;

  /// The reporting currency the server converted the total into.
  final String? currencyCode;

  /// A subscription's currency couldn't be converted — show "—" for the total.
  final bool incomplete;

  @override
  Widget build(BuildContext context) {
    final fmt = currencyFormatFor(currencyCode, decimalDigits: 2);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: context.nc.brandLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Monthly Subscriptions',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.nc.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: incomplete
                            ? '${currencySymbolFor(currencyCode)}—'
                            : fmt.format(totalMonthlyOutflow),
                        style: GoogleFonts.dmMono(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          color: context.nc.brandAccent,
                        ),
                      ),
                      TextSpan(
                        text: '/mo',
                        style: TextStyle(
                          fontSize: 14,
                          color: context.nc.textSecondary,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: NafiaColors.brand,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.repeat_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: context.nc.textSecondary,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _SubscriptionTile extends StatelessWidget {
  const _SubscriptionTile({
    required this.stream,
    required this.avatarColor,
    required this.initials,
    required this.categoryLabel,
  });

  final RecurringStream stream;
  final Color avatarColor;
  final String initials;
  final String categoryLabel;

  @override
  Widget build(BuildContext context) {
    // The row shows the charge in its own currency (Plaid), like every other
    // per-row amount in the app — only the summary total is converted.
    final amtFmt = currencyFormatFor(stream.isoCurrencyCode, decimalDigits: 2);
    final nextDate = DateFormat('MMM d').format(stream.nextExpectedDate);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: glassSurfaceDecoration(context, radius: 16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: avatarColor,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stream.merchantName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$categoryLabel · Next: $nextDate',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.nc.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            amtFmt.format(stream.lastAmount),
            style: GoogleFonts.dmMono(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncingSubscriptions extends StatefulWidget {
  const _SyncingSubscriptions({required this.onRetry});

  final VoidCallback onRetry;

  @override
  State<_SyncingSubscriptions> createState() => _SyncingSubscriptionsState();
}

class _SyncingSubscriptionsState extends State<_SyncingSubscriptions>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: RotationTransition(
                turns: _ctrl,
                child: Icon(
                  Icons.sync_rounded,
                  size: 48,
                  color: context.nc.brandAccent,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Syncing your bank data',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'This can take a moment for newly linked\naccounts. Check back shortly.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.nc.textMuted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: widget.onRetry,
              child: Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.nc.brandLight,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  'Try again',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.nc.brandAccent,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySubscriptions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.repeat_rounded, size: 48, color: context.nc.textMuted),
            SizedBox(height: 14),
            Text(
              'No recurring subscriptions detected',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Connect more accounts or wait for\ntransaction history to accumulate.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.nc.textMuted,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
