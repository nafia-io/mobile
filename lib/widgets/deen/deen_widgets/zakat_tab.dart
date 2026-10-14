part of '../deen_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Zakat tab
//
// Figma: file VMII7deW9m6aFYrvd2We5E, page "Zakat redesign". A greeting, the
// hawl tracker, today's nisab, four tools and a private calculation row.
//
// Frontend only: every figure comes from [zakatOverviewProvider], which holds
// placeholder data until the backend has hawl and nisab logic, and the tools
// have no destination yet — they say so rather than doing nothing.
// ─────────────────────────────────────────────────────────────────────────────

/// Gold for *text* on the cream scaffold. [NafiaColors.gold] is ~2.6:1 there —
/// fine for a glyph, too faint for 11px copy — so light mode takes a deeper
/// step of the same hue (≈4.8:1). Dark mode's surfaces already carry the
/// brand gold at ~5.5:1.
Color _zakatGoldText(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? NafiaColors.gold
    : const Color(0xFF8A6410);

/// A faint wash of [accent] over the card it sits on (Figma `tint/*`).
Color _zakatTint(BuildContext context, Color accent) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Color.alphaBlend(
    accent.withValues(alpha: dark ? 0.16 : 0.10),
    context.nc.surface,
  );
}

class ZakatTabContent extends ConsumerWidget {
  const ZakatTabContent({super.key});

  static const _teal = Color(0xFF0D9488);

  void _comingSoon(BuildContext context, String what) =>
      showTopToast(context, message: '$what is coming soon.');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(zakatOverviewProvider);

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 20, 16, context.navBarClearance + 8),
      children: [
        const _ZakatGreeting(),
        const SizedBox(height: 20),
        _HawlCard(data: data),
        const SizedBox(height: 16),
        _NisabCard(data: data),
        const SizedBox(height: 16),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ZakatTile(
                  icon: Icons.auto_awesome_rounded,
                  accent: NafiaColors.brand,
                  title: 'Calculate zakat',
                  caption: 'Smart, guided review',
                  onTap: () => _comingSoon(context, 'The zakat calculator'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ZakatTile(
                  icon: Icons.volunteer_activism_rounded,
                  accent: NafiaColors.gold,
                  title: 'Pay zakat',
                  caption: 'Give locally or via a partner',
                  onTap: () => _comingSoon(context, 'Paying zakat'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ZakatTile(
                  icon: Icons.menu_book_rounded,
                  accent: context.nc.violet,
                  title: 'Zakat Academy',
                  caption: 'Learn in your preferred format',
                  onTap: () => _comingSoon(context, 'Zakat Academy'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ZakatTile(
                  icon: Icons.history_rounded,
                  accent: _teal,
                  title: 'History & logs',
                  caption: 'Hawl resets and payments',
                  onTap: () => _comingSoon(context, 'Zakat history'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ZakatWideRow(
          icon: Icons.people_outline_rounded,
          accent: _teal,
          title: 'Calculate for someone else',
          caption: 'A private, fully manual calculation',
          onTap: () => _comingSoon(context, 'Calculating for someone else'),
        ),
      ],
    );
  }
}

// ── Greeting ────────────────────────────────────────────────────────────────

class _ZakatGreeting extends StatelessWidget {
  const _ZakatGreeting();

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YOUR ZAKAT COMPANION',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: _zakatGoldText(context),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'How can we help you today?',
          style: NafiaNumberText.style(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: nc.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your finances, hawl and nisab, brought together with clarity.',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            height: 1.4,
            color: nc.textSecondary,
          ),
        ),
      ],
    );
  }
}

// ── Hawl & nisab tracker ────────────────────────────────────────────────────

class _HawlCard extends StatelessWidget {
  final ZakatOverview data;
  const _HawlCard({required this.data});

  static const _label = Color(0xFFF2D180);

  static Widget _meta(String text, Color color) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: color),
  );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final soft = Colors.white.withValues(alpha: 0.85);
    final gradient = dark
        ? const [Color(0xFF1E3A8A), Color(0xFF0F1A33)]
        : const [NafiaColors.brand, NafiaColors.brandDeep];

    return Semantics(
      container: true,
      label:
          'Hawl and nisab tracker. Month ${data.hawlMonth} of ${data.hawlMonths}, '
          '${data.aboveNisab ? 'above' : 'below'} nisab. '
          '${data.monthsRemaining} ${data.monthsRemaining == 1 ? 'month' : 'months'} remaining. Due ${data.dueHijri}.',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: NafiaColors.brandDeep.withValues(
                    alpha: dark ? 0.35 : 0.22,
                  ),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: CustomPaint(
                painter: const _HawlRingsPainter(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_month_rounded,
                            size: 16,
                            color: _label,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'HAWL & NISAB TRACKER',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.9,
                                color: _label,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _StatusChip(aboveNisab: data.aboveNisab),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Month ${data.hawlMonth} of ${data.hawlMonths}',
                        style: NafiaNumberText.style(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _MonthSegments(
                        filled: data.hawlMonth,
                        total: data.hawlMonths,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: _meta(
                              '${data.monthsRemaining} '
                              '${data.monthsRemaining == 1 ? 'month' : 'months'}'
                              ' remaining',
                              soft,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(child: _meta('Due ${data.dueHijri}', soft)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 16,
                            color: soft,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Checked daily using your connected balances',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: soft,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final bool aboveNisab;
  const _StatusChip({required this.aboveNisab});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: aboveNisab
                  ? const Color(0xFF34D399)
                  : const Color(0xFFFBBF24),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            aboveNisab ? 'Above nisab' : 'Below nisab',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// One segment per month of the hawl, the elapsed ones in gold. Fills in once
/// when the tab first appears; reduce-motion lands on the final state.
class _MonthSegments extends StatelessWidget {
  final int filled;
  final int total;
  const _MonthSegments({required this.filled, required this.total});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: still ? Duration.zero : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final track = Colors.white.withValues(alpha: 0.2);
        return Row(
          children: [
            for (var i = 0; i < total; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    color: i < filled
                        ? Color.lerp(
                            track,
                            NafiaColors.gold,
                            (t * filled - i).clamp(0.0, 1.0),
                          )
                        : track,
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

class _HawlRingsPainter extends CustomPainter {
  const _HawlRingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final c = Offset(size.width - 20, 10);
    canvas.drawCircle(
      c,
      75,
      paint..color = Colors.white.withValues(alpha: 0.07),
    );
    canvas.drawCircle(
      c,
      115,
      paint..color = Colors.white.withValues(alpha: 0.05),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── Today's nisab ───────────────────────────────────────────────────────────

class _NisabCard extends StatelessWidget {
  final ZakatOverview data;
  const _NisabCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      borderRadius: BorderRadius.circular(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Today’s nisab',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Live spot estimate · updated ${data.updatedLabel}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: nc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                button: true,
                label: 'About nisab',
                child: Material(
                  color: nc.muted,
                  shape: const CircleBorder(),
                  child: InkResponse(
                    key: const Key('zakat-nisab-info'),
                    customBorder: const CircleBorder(),
                    onTap: () => showInfoSheet(
                      context,
                      title: 'About nisab',
                      message: _nisabExplainer(data),
                    ),
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: nc.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _MetalCell(
                    icon: Icons.toll_rounded,
                    label: 'Gold · ${data.goldGrams}g',
                    value: formatAmount(data.goldValue, data.currency),
                    fill: _zakatTint(context, NafiaColors.gold),
                    accent: _zakatGoldText(context),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetalCell(
                    icon: Icons.balance_rounded,
                    label: 'Silver · ${data.silverGrams}g',
                    value: formatAmount(data.silverValue, data.currency),
                    fill: nc.muted,
                    accent: nc.brandAccent,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _zakatTint(context, NafiaColors.brand),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.verified_outlined, size: 18, color: nc.brandAccent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _basisNote(data.basis),
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: nc.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _basisNote(NisabBasis basis) => switch (basis) {
    NisabBasis.silver =>
      'Nafia uses the lower silver threshold, a scholarly preference that '
          'benefits more people in need. Gold remains visible for transparency.',
    NisabBasis.gold =>
      'Nafia uses the gold threshold. Silver remains visible for '
          'transparency.',
  };

  static String _nisabExplainer(ZakatOverview data) =>
      'Nisab is the minimum wealth a Muslim must hold, for one full lunar '
      'year (the hawl), before zakat is due. It is measured as '
      '${data.goldGrams} g of gold or ${data.silverGrams} g of silver.\n\n'
      '${_basisNote(data.basis)}\n\n'
      'The values shown are live spot estimates and move through the day. '
      'This is guidance, not a ruling: for your own situation, ask a '
      'scholar you trust.';
}

class _MetalCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color fill;
  final Color accent;

  const _MetalCell({
    required this.icon,
    required this.label,
    required this.value,
    required this.fill,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: GoogleFonts.dmMono(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: context.nc.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Tools ───────────────────────────────────────────────────────────────────

class _ZakatBadge extends StatelessWidget {
  final IconData icon;
  final Color accent;
  const _ZakatBadge({required this.icon, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: _zakatTint(context, accent),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, size: 22, color: accent),
    );
  }
}

class _ZakatTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String caption;
  final VoidCallback onTap;

  const _ZakatTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.caption,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: '$title. $caption',
      child: ExcludeSemantics(
        child: GlassCard(
          tint: accent,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ZakatBadge(icon: icon, accent: accent),
              const SizedBox(height: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: nc.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                caption,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: nc.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZakatWideRow extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String caption;
  final VoidCallback onTap;

  const _ZakatWideRow({
    required this.icon,
    required this.accent,
    required this.title,
    required this.caption,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: '$title. $caption',
      child: ExcludeSemantics(
        child: GlassCard(
          tint: accent,
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
          child: Row(
            children: [
              _ZakatBadge(icon: icon, accent: accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      caption,
                      style: TextStyle(fontSize: 12, color: nc.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 22, color: nc.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
