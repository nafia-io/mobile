part of '../deen_widgets.dart';

// ── Donation detail sheet (read-only — manual/recurring/round-up entries) ─────

void showSadaqahDonationDetail(BuildContext context, SadaqahFeedItem item) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _SadaqahDonationSheet(item: item),
  );
}

/// One gift: whose it went to (their own icon), what and when, and — when the charity issued one — the
/// tax receipt, downloadable right here without opening the receipts screen.
class _SadaqahDonationSheet extends ConsumerStatefulWidget {
  final SadaqahFeedItem item;
  const _SadaqahDonationSheet({required this.item});

  @override
  ConsumerState<_SadaqahDonationSheet> createState() => _SadaqahDonationSheetState();
}

class _SadaqahDonationSheetState extends ConsumerState<_SadaqahDonationSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _download(FeedTaxReceipt receipt) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(receiptFileServiceProvider).downloadById(receipt.id, serial: receipt.serial);
      if (mounted) setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final item = widget.item;
    final meta = _sadaqahSourceMeta[item.source]!;
    final receipt = item.taxReceipt;
    final charity = item.charityName ?? item.title;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: nc.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 22),
              Center(
                child: MasjidLogo.named(
                  id: item.charityOrganizationId ?? 0,
                  name: charity,
                  logoUrl: item.logoUrl,
                  size: 60,
                  radius: 18,
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: Text(
                  formatAmount(item.amount, item.currency),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: nc.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  charity,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: nc.textSecondary),
                ),
              ),
              const SizedBox(height: 22),
              if (item.charityName != null) _SadaqahDetailRow(label: 'Fund', value: item.title),
              _SadaqahDetailRow(label: 'Type', value: meta.label),
              _SadaqahDetailRow(label: 'Date', value: DateFormat('MMM d, yyyy').format(item.date)),
              if (receipt != null) ...[const SizedBox(height: 14), _receiptBlock(context, receipt)],
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptBlock(BuildContext context, FeedTaxReceipt receipt) {
    final nc = context.nc;
    if (receipt.cancelled) {
      return Container(
        key: const Key('sadaqah-sheet-receipt-cancelled'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: nc.negativeSurface, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.block_rounded, size: 18, color: nc.negative),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                receipt.cancelledExplanation,
                style: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600, color: nc.textPrimary),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      key: const Key('sadaqah-sheet-receipt'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(color: nc.scaffold, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CountryFlag(country: receipt.country, width: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      receipt.label,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: nc.textPrimary),
                    ),
                    const SizedBox(height: 1),
                    Text(receipt.serial, style: TextStyle(fontSize: 12, color: nc.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              key: const Key('sadaqah-sheet-receipt-error'),
              style: TextStyle(fontSize: 12.5, color: nc.negative),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              key: const Key('sadaqah-sheet-download'),
              onPressed: (_busy || !receipt.ready) ? null : () => _download(receipt),
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.download_rounded, size: 20),
              label: Text(
                !receipt.ready
                    ? 'Preparing your receipt…'
                    : _busy
                    ? 'Getting your receipt…'
                    : 'Download receipt (PDF)',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: NafiaColors.brand,
                foregroundColor: Colors.white,
                disabledBackgroundColor: NafiaColors.brand.withValues(alpha: 0.5),
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SadaqahDetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _SadaqahDetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: context.nc.textMuted)),
          Text(
            value,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
          ),
        ],
      ),
    );
  }
}

// ── Sadaqah menu sheet (opened from the Deen screen's "+" button) ─────────────

enum _SadaqahMenuChoice { donate, roundUps, taxReceipts }

void showSadaqahMenuSheet(BuildContext context) async {
  final choice = await showActionSheetMenu<_SadaqahMenuChoice>(
    context,
    title: 'Sadaqah',
    subtitle: "Choose how you'd like to give",
    headerLeading: Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(color: context.nc.brandLight, borderRadius: BorderRadius.circular(14)),
      child: const Center(child: Text('🕌', style: TextStyle(fontSize: 24))),
    ),
    items: [
      ActionSheetMenuItem(
        icon: Icons.mosque_rounded,
        iconBackground: context.nc.brandLight,
        iconColor: NafiaColors.brand,
        title: 'Make a Donation',
        subtitle: 'Give to a verified masjid or org',
        value: _SadaqahMenuChoice.donate,
      ),
      ActionSheetMenuItem(
        icon: Icons.currency_exchange_rounded,
        iconBackground: context.nc.goldLight,
        iconColor: NafiaColors.gold,
        title: 'Configure Round-Ups',
        subtitle: 'Donate spare change automatically',
        value: _SadaqahMenuChoice.roundUps,
      ),
      ActionSheetMenuItem(
        icon: Icons.receipt_long_rounded,
        iconBackground: context.nc.positiveSurface,
        iconColor: context.nc.positive,
        title: 'Tax Receipts',
        subtitle: 'View and download your receipts',
        value: _SadaqahMenuChoice.taxReceipts,
      ),
    ],
  );
  if (!context.mounted) return;
  switch (choice) {
    case _SadaqahMenuChoice.donate:
      context.push('/donate/masjid');
    case _SadaqahMenuChoice.roundUps:
      context.push('/insights/round-ups');
    case _SadaqahMenuChoice.taxReceipts:
      context.push('/tax-receipts');
    case null:
      break;
  }
}

// ── Total card ────────────────────────────────────────────────────────────────

class _SadaqahTotalCard extends StatelessWidget {
  final double total;
  final String currency;
  final Map<String, double> byCurrency;
  final Map<String, double> unconvertible;
  final bool isLoading;

  const _SadaqahTotalCard({
    required this.total,
    required this.currency,
    required this.byCurrency,
    required this.unconvertible,
    required this.isLoading,
  });

  static const _hadith = '"The best charity is that given when you are in need." — Prophet ﷺ';

  static final TextStyle _amountStyle = GoogleFonts.fraunces(
    fontSize: 36,
    fontWeight: FontWeight.w300,
    color: Colors.white,
    letterSpacing: -0.5,
  );

  static const TextStyle _pillTextStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white);

  static Widget _breakdownPill() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(50)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.pie_chart_outline_rounded, size: 12, color: Colors.white.withValues(alpha: 0.9)),
        const SizedBox(width: 4),
        Text('Breakdown', style: _pillTextStyle.copyWith(color: Colors.white.withValues(alpha: 0.9))),
      ],
    ),
  );

  /// Only worth a breakdown when gifts actually span currencies, or one of them
  /// couldn't be converted into the primary currency.
  bool get isMultiCurrency => byCurrency.length > 1 || unconvertible.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final formatted = formatAmount(total, currency);
    final tappable = isMultiCurrency && !isLoading;

    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: NafiaColors.brand, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The pill slot on the right is ALWAYS a pill-shaped box — the real pill
          // once a multi-currency total lands, a skeleton while loading, and an
          // invisible copy otherwise — so the row keeps the pill's (taller) height
          // in every state and the amount below never shifts.
          Row(
            children: [
              Text(
                'Your Sadaqah',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.8)),
              ),
              const Spacer(),
              if (isMultiCurrency && !isLoading)
                _breakdownPill()
              else if (isLoading)
                Stack(
                  children: [
                    Opacity(opacity: 0, child: _breakdownPill()),
                    const Positioned.fill(
                      child: SkeletonPulse(borderRadius: 50, color: Colors.white, minOpacity: 0.18, maxOpacity: 0.4),
                    ),
                  ],
                )
              else
                Opacity(opacity: 0, child: _breakdownPill()),
            ],
          ),
          const SizedBox(height: 6),
          if (isLoading)
            SkeletonText(
              style: _amountStyle,
              sample: r'$00,000.00',
              color: Colors.white,
              widthFactor: 0.62,
              heightFactor: 0.5,
              borderRadius: 8,
              minOpacity: 0.25,
              maxOpacity: 0.55,
            )
          else
            Text(formatted, style: _amountStyle),
          const SizedBox(height: 12),
          Text(_hadith, style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.75), height: 1.4)),
        ],
      ),
    );

    if (!tappable) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showSadaqahCurrencyBreakdownSheet(
        context,
        total: total,
        currency: currency,
        byCurrency: byCurrency,
        unconvertible: unconvertible,
      ),
      child: card,
    );
  }
}

// ── Currency breakdown sheet ─────────────────────────────────────────────────

/// Opened by tapping the "Your Sadaqah" card when gifts span more than one
/// currency. Shows the converted headline figure, then every native per-currency
/// bucket behind it, and finally anything still waiting on an exchange rate.
void showSadaqahCurrencyBreakdownSheet(
  BuildContext context, {
  required double total,
  required String currency,
  required Map<String, double> byCurrency,
  required Map<String, double> unconvertible,
}) {
  final buckets = byCurrency.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final stuck = unconvertible.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: context.nc.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Sadaqah by currency',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Donations are counted in the currency they were made in, then '
                'converted to ${currency.toUpperCase()} at today\'s exchange '
                'rates — not necessarily the rate when each donation was made.',
                style: TextStyle(fontSize: 13, color: context.nc.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 20),
              _SadaqahDetailRow(label: 'Total in ${currency.toUpperCase()}', value: formatAmount(total, currency)),
              const Divider(height: 20),
              for (final e in buckets)
                _SadaqahDetailRow(label: e.key.toUpperCase(), value: formatAmount(e.value, e.key)),
              if (stuck.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Waiting on an exchange rate',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.nc.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Not in the total above — it stays counted and will convert '
                  'once a rate is available.',
                  style: TextStyle(fontSize: 12.5, color: context.nc.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 8),
                for (final e in stuck)
                  _SadaqahDetailRow(label: e.key.toUpperCase(), value: formatAmount(e.value, e.key)),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

// ── Empty state for donations list ────────────────────────────────────────────

class _SadaqahEmptyList extends StatelessWidget {
  const _SadaqahEmptyList();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No sadaqah yet.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              'Give a little. The akhira returns are unmatched.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.nc.textMuted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Zakat tab content (redirect)
// ─────────────────────────────────────────────────────────────────────────────

class ZakatTabContent extends StatelessWidget {
  final VoidCallback onNavigate;
  const ZakatTabContent({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AppEmptyState(
        icon: Icons.star_rounded,
        accentColor: context.nc.warning,
        title: 'Zakat',
        message:
            'Calculate your annual Zakat based on your nisab, give to verified causes, and track your obligations.',
        buttonLabel: 'Open Zakat',
        onButtonTap: onNavigate,
      ),
    );
  }
}

/// "Create a pay-down goal" under the date, with the monthly amount it would mean, worked out here
/// (the debt's own amount over the months to its date) so the figure appears as the user types. The
/// server makes the goal and its real plan when the debt is saved.
class _PayDownGoalToggle extends StatelessWidget {
  final bool on;
  final double? amount;
  final DateTime? dueDate;
  final String currency;
  final ValueChanged<bool> onChanged;

  const _PayDownGoalToggle({
    required this.on,
    required this.amount,
    required this.dueDate,
    required this.currency,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final teal = GoalTone.teal.color(context);
    final due = dueDate;
    final now = DateTime.now();
    final months = due == null ? null : ((due.year - now.year) * 12 + due.month - now.month + 1).clamp(1, 1200);
    final monthly = (amount != null && amount! > 0 && months != null) ? amount! / months : null;
    return Container(
      key: const Key('amanah-paydown-toggle'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: teal.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: teal.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GoalIconBadge(icon: GoalIcon.debtFree, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Create a pay-down goal',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: nc.textPrimary),
                    ),
                    Text('Track it with a monthly plan', style: TextStyle(fontSize: 11.5, color: nc.textSecondary)),
                  ],
                ),
              ),
              NafiaSwitch(value: on, onChanged: onChanged),
            ],
          ),
          if (on) ...[
            const SizedBox(height: 10),
            if (monthly != null)
              Text(
                '${_fmtAmount(monthly, currency)} a month for $months ${months == 1 ? 'month' : 'months'}',
                key: const Key('amanah-paydown-monthly'),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: nc.textPrimary),
              )
            else
              Text(
                'Add a payback date to spread it over the months.',
                style: TextStyle(fontSize: 12, color: nc.textSecondary),
              ),
            const SizedBox(height: 4),
            Text(
              'Payments you link to the goal update this debt.',
              style: TextStyle(fontSize: 11.5, color: nc.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
