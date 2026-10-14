part of '../home_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Nafia Logo (crescent + italic "nafia" in Fraunces)
// ─────────────────────────────────────────────────────────────────────────────

class _NafiaLogo extends StatelessWidget {
  const _NafiaLogo();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const NafiaMark(height: 22),
        const SizedBox(width: 8),
        Text(
          'nafia',
          style: GoogleFonts.fraunces(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            fontStyle: FontStyle.italic,
            color: Colors.white,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  /// Drawn as a badge over the icon when > 0, capped at "9+".
  ///
  /// Capped for *display* only — the count itself stays exact upstream, so nothing
  /// downstream has to work out what a badge reading "9+" actually meant.
  final int badgeCount;

  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    // A compact icon button reads its own press feedback most clearly with a
    // more pronounced sink than a full card gets — see pressable_scale.dart.
    return PressableScale(
      onTap: onTap,
      scale: 0.86,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Stack(
          // The badge overhangs the circle, so it must not be clipped to it.
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            if (badgeCount > 0)
              Positioned(
                top: -2,
                right: -2,
                child: _HeaderBadge(count: badgeCount),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderBadge extends StatelessWidget {
  const _HeaderBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = count > 9 ? '9+' : '$count';
    return Container(
      // A pill rather than a fixed circle: "9+" is wider than "3", and a circle
      // sized for the wider case looks wrong around a single digit.
      constraints: const BoxConstraints(minWidth: 18),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: NafiaColors.gold,
        borderRadius: BorderRadius.circular(9),
        // The header is a brand gradient and the badge is gold; a ring in the
        // header's own ink is what keeps the two from bleeding into each other.
        border: Border.all(color: NafiaColors.brandDeep, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        key: const ValueKey('home-notification-badge'),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          height: 1,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Hero pager — three horizontally swipeable slides sharing one layout:
//   0  This month   net (income − spent) + the month's income/spent/sadaqah
//   1  This year     net for the year + the year's totals
//   2  All time      total net worth + lifetime totals
// Same styling on every slide; only the values and the label/subtitle change.
// The slide the user last had open is restored from HomeHeroPagePref; each
// slide's figures load lazily (a null bucket renders as skeletons) as it is
// swiped to. A horizontal dot indicator floats over the bottom of the swipe
// area. Each page is inset so adjacent slides don't butt together mid-swipe.
// ─────────────────────────────────────────────────────────────────────────────

class _HeroPager extends StatefulWidget {
  final String currency;

  /// Null until the first response — the all-time headline shows a skeleton then.
  final String? netWorthHeadline;
  final int accountCount;
  final HomePeriodTotals? month;
  final HomePeriodTotals? year;
  final HomePeriodTotals? allTime;
  final DebtSummary? debtMonth;
  final DebtSummary? debtYear;
  final DebtSummary? debtAllTime;
  final String monthLabel;
  final String yearLabel;
  final ValueChanged<HomePeriod> onPeriodShown;
  final bool showSadaqah;
  final bool showDebt;
  final VoidCallback? onNetWorthTap;

  const _HeroPager({
    required this.currency,
    required this.netWorthHeadline,
    required this.accountCount,
    required this.month,
    required this.year,
    required this.allTime,
    this.debtMonth,
    this.debtYear,
    this.debtAllTime,
    required this.monthLabel,
    required this.yearLabel,
    required this.onPeriodShown,
    this.showSadaqah = true,
    this.showDebt = true,
    this.onNetWorthTap,
  });

  @override
  State<_HeroPager> createState() => _HeroPagerState();
}

class _HeroPagerState extends State<_HeroPager> {
  late final PageController _controller;
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = HomeHeroPagePref.current;
    _controller = PageController(initialPage: _page);
    _controller.addListener(_onScroll);
    // Ask for the restored slide's figures once we're mounted.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onPeriodShown(HomePeriod.forPage(_page));
    });
  }

  void _onScroll() {
    final p = _controller.page?.round() ?? _page;
    if (p == _page) return;
    setState(() => _page = p);
    HomeHeroPagePref.save(p);
    widget.onPeriodShown(HomePeriod.forPage(p));
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = currencyFormatFor(widget.currency, decimalDigits: 2);
    final accountsLine = widget.accountCount == 0
        ? 'No accounts linked yet'
        : 'Across ${widget.accountCount} account'
              '${widget.accountCount == 1 ? '' : 's'} · Updated now';

    // "—" when the server couldn't convert every currency into the reporting
    // currency: the figure would understate reality, so don't show a number.
    String? net(HomePeriodTotals? t) =>
        t == null ? null : (t.incomplete ? '—' : fmt.format(t.net));

    final slides = <Widget>[
      _HeroSlide(
        label: 'Net this month',
        headline: net(widget.month),
        subtitle: widget.monthLabel,
        totals: widget.month,
        debt: widget.debtMonth,
        currencyFmt: fmt,
        currency: widget.currency,
        showSadaqah: widget.showSadaqah,
        showDebt: widget.showDebt,
      ),
      _HeroSlide(
        label: 'Net this year',
        headline: net(widget.year),
        subtitle: widget.yearLabel,
        totals: widget.year,
        debt: widget.debtYear,
        currencyFmt: fmt,
        currency: widget.currency,
        showSadaqah: widget.showSadaqah,
        showDebt: widget.showDebt,
      ),
      _HeroSlide(
        label: 'Total Net Worth',
        headline: widget.netWorthHeadline,
        subtitle: accountsLine,
        debt: widget.debtAllTime,
        totals: widget.allTime,
        currencyFmt: fmt,
        currency: widget.currency,
        showSadaqah: widget.showSadaqah,
        showDebt: widget.showDebt,
        onTap: widget.onNetWorthTap,
      ),
    ];

    return Stack(
      children: [
        PageView(
          controller: _controller,
          physics: const BouncingScrollPhysics(),
          children: [
            for (final slide in slides)
              Padding(
                // Inset each page so the slides keep a gutter between them
                // while dragging instead of sitting edge-to-edge.
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: slide,
              ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 14,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(slides.length, (i) {
                final active = i == _page;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 16 : 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: active ? 0.9 : 0.32),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroSlide extends StatelessWidget {
  final String label;

  /// Null renders a skeleton bar in place of the big figure.
  final String? headline;
  final String subtitle;

  /// Null renders skeleton chips.
  final HomePeriodTotals? totals;

  /// The Debt chip — see `HomeSummary.debtFor` for why this is threaded
  /// per-slide. Null (still loading, or genuinely never fetched) simply
  /// omits the chip rather than reserving space for it; [DebtSummary.hasDebt]
  /// is what actually decides whether it's worth showing once loaded.
  final DebtSummary? debt;
  final NumberFormat currencyFmt;
  final String currency;

  /// Hides the Sadaqah/Debt chips when false — see
  /// `HomeDisplayPrefsProvider`. Debt still only ever shows when there's
  /// actually debt to report (`DebtSummary.hasDebt`); this only adds another
  /// gate on top.
  final bool showSadaqah;
  final bool showDebt;

  /// Opens the net-worth breakdown sheet — only set on the "Total Net Worth"
  /// slide.
  final VoidCallback? onTap;

  const _HeroSlide({
    required this.label,
    required this.headline,
    required this.subtitle,
    required this.totals,
    this.debt,
    required this.currencyFmt,
    required this.currency,
    this.showSadaqah = true,
    this.showDebt = true,
    this.onTap,
  });

  static final TextStyle _headlineStyle = GoogleFonts.fraunces(
    fontSize: 40,
    fontWeight: FontWeight.w300,
    color: Colors.white,
    letterSpacing: -0.5,
  );

  @override
  Widget build(BuildContext context) {
    final loadingChips = totals == null;
    // "—" when a needed currency conversion failed server-side — see net() above.
    // Compact (71.08K) rather than the full form, which overflows the chip's
    // fixed width into an ellipsis for anyone with real income/spend figures.
    String chip(double v) => loadingChips
        ? ''
        : (totals!.incomplete ? '—' : formatCompactAmount(v, currency));
    final headlineColumn = Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.6),
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 8),
        if (headline == null)
          SkeletonText(
            style: _headlineStyle,
            sample: r'$00,000.00',
            color: Colors.white,
            align: Alignment.center,
            widthFactor: 0.68,
            heightFactor: 0.5,
            borderRadius: 10,
            minOpacity: 0.20,
            maxOpacity: 0.45,
          )
        else
          Text(
            headline!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _headlineStyle,
          ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 14,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ],
          ],
        ),
      ],
    );
    return Column(
      children: [
        Center(
          child: onTap == null
              ? headlineColumn
              : GestureDetector(
                  onTap: onTap,
                  behavior: HitTestBehavior.opaque,
                  child: headlineColumn,
                ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _StatChip(
                label: 'Income',
                value: chip(totals?.income ?? 0),
                valueColor: const Color(0xFF56C27A),
                isLoading: loadingChips,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatChip(
                label: 'Spent',
                value: chip(totals?.spent ?? 0),
                valueColor: const Color(0xFFF5C242),
                isLoading: loadingChips,
              ),
            ),
            if (showSadaqah) ...[
              const SizedBox(width: 10),
              Expanded(
                child: _StatChip(
                  label: 'Sadaqah',
                  value: chip(totals?.sadaqah ?? 0),
                  valueColor: const Color(0xFFFF7070),
                  isLoading: loadingChips,
                ),
              ),
            ],
            if (showDebt && debt != null && debt!.hasDebt) ...[
              const SizedBox(width: 10),
              Expanded(
                child: _StatChip(
                  label: 'Debt',
                  value: debt!.incomplete
                      ? '—'
                      : formatCompactAmount(debt!.owed, currency),
                  valueColor: const Color(0xFFFF9F5A),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final bool isLoading;

  const _StatChip({
    required this.label,
    required this.value,
    required this.valueColor,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final valueStyle = GoogleFonts.dmMono(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      color: valueColor,
    );
    return GlassOnColor(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      borderRadius: BorderRadius.circular(14),
      baseAlpha: 0.09,
      child: Column(
        children: [
          if (isLoading)
            SkeletonText(
              style: valueStyle,
              sample: r'$0,000',
              color: Colors.white,
              align: Alignment.center,
              widthFactor: 0.82,
              heightFactor: 0.56,
              borderRadius: 5,
              minOpacity: 0.20,
              maxOpacity: 0.45,
            )
          else
            // Scale down rather than ellipsise: a figure that doesn't quite fit
            // (a long currency symbol, a negative) should shrink, never read "€25.7…".
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: valueStyle, maxLines: 1),
            ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}
