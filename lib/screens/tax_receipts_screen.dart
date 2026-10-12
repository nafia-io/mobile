import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/tax_receipt.dart';
import '../providers/tax_receipts_provider.dart';
import '../services/receipt_file_service.dart';
import '../utils/currency_format.dart';
import '../widgets/brand_hero_card.dart';
import '../widgets/empty_state_placeholder.dart';
import '../widgets/fetch_error.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/tap_scale_button.dart';
import '../widgets/top_toast.dart';
import '../widgets/tax_receipts/country_flag.dart';
import '../widgets/insights/year_picker.dart';
import '../widgets/reports/year_pill.dart';
import '../widgets/tax_receipts/tax_receipt_row.dart';
import '../widgets/tax_receipts/tax_receipt_sheet.dart';

/// Every tax receipt the donor has been issued, by year, each one a tap from its PDF.
///
/// The receipts themselves are made when a gift goes through and kept on the server; this screen
/// lists them and asks for a short-lived link each time one is downloaded, so there is nothing to
/// sync and a receipt can be fetched again at any point.
class TaxReceiptsScreen extends ConsumerStatefulWidget {
  /// The clock, so a test can say what year it is; null reads the device's.
  final DateTime? now;

  const TaxReceiptsScreen({super.key, this.now});

  @override
  ConsumerState<TaxReceiptsScreen> createState() => _TaxReceiptsScreenState();
}

class _TaxReceiptsScreenState extends ConsumerState<TaxReceiptsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(taxReceiptsProvider.notifier).fetch();
    });
  }

  Future<void> _addDetails() async {
    final saved = await context.push<bool>('/donor-details');
    if (saved == true && mounted) {
      // Receipts for earlier gifts are issued as the details are saved; show them.
      await ref.read(taxReceiptsProvider.notifier).fetch();
    }
  }

  Future<void> _open(TaxReceipt receipt) {
    return showTaxReceiptSheet(
      context,
      receipt: receipt,
      // A failed download is not a closed sheet: the sheet shows the reason beside the button.
      onDownload: () => ref.read(receiptFileServiceProvider).download(receipt),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final state = ref.watch(taxReceiptsProvider);
    final page = state.page;
    return Scaffold(
      backgroundColor: nc.scaffold,
      appBar: const NafiaAppBar(title: 'Tax receipts'),
      body: RefreshIndicator(
        onRefresh: () => ref.read(taxReceiptsProvider.notifier).fetch(year: state.year),
        child: _body(context, state, page),
      ),
    );
  }

  Widget _body(BuildContext context, TaxReceiptsState state, TaxReceiptsPage? page) {
    final bottom = MediaQuery.paddingOf(context).bottom + 28;
    if (page == null && state.error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.6,
            child: Center(
              child: FetchErrorState(onRetry: () => ref.read(taxReceiptsProvider.notifier).fetch(year: state.year)),
            ),
          ),
        ],
      );
    }
    if (page == null) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
        children: [
          Container(
            key: const Key('receipts-skeleton'),
            height: 128,
            decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(20)),
          ),
          const SizedBox(height: 20),
          for (var i = 0; i < 4; i++) ...[const TaxReceiptRowSkeleton(), const SizedBox(height: 10)],
        ],
      );
    }

    final groups = _byMonth(page.receipts);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
      children: [
        // The year, as a pill in the app's own filter shape (the month pill's sibling).
        Align(
          alignment: Alignment.centerLeft,
          child: YearPill(key: const Key('receipts-year-pill'), year: page.year, onTap: () => _pickYear(page)),
        ),
        const SizedBox(height: 14),
        _SummaryCard(page: page),
        if (!page.donorProfileComplete) ...[
          const SizedBox(height: 14),
          _DetailsBanner(onTap: _addDetails),
        ] else if (page.pendingCount > 0) ...[
          const SizedBox(height: 14),
          _PendingNote(count: page.pendingCount),
        ],
        const SizedBox(height: 20),
        if (page.receipts.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 36),
            child: EmptyStatePlaceholder(
              icon: Icons.receipt_long_outlined,
              title: page.year == _now.year ? 'No tax receipts yet' : 'No receipts for ${page.year}',
              subtitle:
                  'When you give to a charity that issues them, your receipt appears here and in your email, inshaAllah.',
            ),
          )
        else
          for (final g in groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                g.label.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: context.nc.textMuted,
                ),
              ),
            ),
            for (final r in g.receipts) ...[
              TaxReceiptRow(key: ValueKey('receipt-${r.id}'), receipt: r, onTap: () => _open(r)),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  DateTime get _now => widget.now ?? DateTime.now();

  /// Years run from the first the app existed to the current one (or the latest with a receipt).
  Future<void> _pickYear(TaxReceiptsPage page) async {
    final latest = [_now.year, ...page.years].reduce((a, b) => a > b ? a : b);
    final picked = await showYearPicker(
      context,
      selected: page.year,
      firstYear: kFirstReceiptYear,
      lastYear: latest,
      now: _now,
    );
    if (picked != null && picked != page.year && mounted) {
      ref.read(taxReceiptsProvider.notifier).selectYear(picked);
    }
  }

  static List<_MonthGroup> _byMonth(List<TaxReceipt> receipts) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final groups = <_MonthGroup>[];
    for (final r in receipts) {
      final label = '${months[r.giftDate.month - 1]} ${r.giftDate.year}';
      if (groups.isEmpty || groups.last.label != label) groups.add(_MonthGroup(label, []));
      groups.last.receipts.add(r);
    }
    return groups;
  }
}

class _MonthGroup {
  final String label;
  final List<TaxReceipt> receipts;
  _MonthGroup(this.label, this.receipts);
}

/// What was receipted this year, per country and currency — the figure a return is filled in from.
class _SummaryCard extends StatelessWidget {
  final TaxReceiptsPage page;
  const _SummaryCard({required this.page});

  @override
  Widget build(BuildContext context) {
    return BrandHeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HeroLabel('Receipted in ${page.year}'),
          const SizedBox(height: 10),
          if (page.totals.isEmpty)
            Text('Nothing yet', key: const Key('receipts-total-empty'), style: heroFigureStyle.copyWith(fontSize: 26))
          else
            for (var i = 0; i < page.totals.length; i++) ...[
              if (i > 0) ...[const SizedBox(height: 12), const HeroDivider(), const SizedBox(height: 12)],
              _TotalLine(total: page.totals[i], single: page.totals.length == 1),
            ],
          const SizedBox(height: 14),
          Text(
            'These are the amounts on your official receipts — what to enter for your ${page.year} return.',
            style: TextStyle(fontSize: 12, height: 1.4, color: Colors.white.withValues(alpha: 0.75)),
          ),
        ],
      ),
    );
  }
}

class _TotalLine extends StatelessWidget {
  final TaxReceiptTotal total;
  final bool single;
  const _TotalLine({required this.total, required this.single});

  @override
  Widget build(BuildContext context) {
    final authority = total.country == 'CA' ? 'CRA' : 'IRS';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(11),
          ),
          child: CountryFlag(country: total.country, width: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${TaxReceiptInfo.countryNameFor(total.country)} · $authority',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.8)),
              ),
              Text(
                '${total.count} ${total.count == 1 ? 'receipt' : 'receipts'}',
                style: TextStyle(fontSize: 11.5, color: Colors.white.withValues(alpha: 0.65)),
              ),
            ],
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${formatMinorUnits(total.amountMinor, total.currency)} ${total.currency}',
            key: Key('receipts-total-${total.country}'),
            style: heroFigureStyle.copyWith(fontSize: single ? 26 : 22),
          ),
        ),
      ],
    );
  }
}

class _DetailsBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _DetailsBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: 'Add your legal name and mailing address to receive tax receipts',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          key: const Key('receipts-details-banner'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: nc.warningSurface, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Icon(Icons.assignment_ind_outlined, color: nc.warning),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add your legal name and address',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'A tax receipt carries both. Add them and your receipts are issued.',
                      style: TextStyle(fontSize: 12.5, height: 1.35, color: nc.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: nc.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingNote extends StatelessWidget {
  final int count;
  const _PendingNote({required this.count});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      key: const Key('receipts-pending'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: nc.brandLight, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Icon(Icons.hourglass_empty_rounded, color: nc.brandAccent, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              count == 1
                  ? '1 gift is waiting for its receipt. It appears here as soon as it is issued.'
                  : '$count gifts are waiting for their receipts. They appear here as soon as they are issued.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: nc.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps `showTopToast` reachable for callers that want to say a download failed outside the sheet.
void showReceiptError(BuildContext context, Object error) =>
    showTopToast(context, message: error.toString().replaceFirst('Exception: ', ''));
