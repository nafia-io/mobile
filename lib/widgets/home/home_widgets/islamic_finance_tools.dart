part of '../home_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Islamic Finance Tools
// ─────────────────────────────────────────────────────────────────────────────

class IslamicToolsRow extends ConsumerWidget {
  const IslamicToolsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeSummaryProvider);
    final amanah = ref.watch(amanahSummaryProvider);
    final amana = _amanaFigure(amanah);
    final sadaqah = _sadaqahFigure(home);

    // The tiles share one height: a tool with no figure (Zakat) must not sit
    // shorter than its neighbours, so each card stretches and anchors its well low.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _IslamicToolCard(
              feature: FeatureIcon.amana,
              title: 'Amana',
              figure: amana,
              color: context.nc.violet,
              onTap: () => openDeen(context, DeenSection.amanah),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _IslamicToolCard(
              feature: FeatureIcon.sadaqah,
              title: 'Sadaqah',
              figure: sadaqah,
              color: NafiaColors.gold,
              // Donating is a write flow end to end — a lapsed user is sent to renew.
              onTap: guardedWrite(
                ref,
                context,
                () => context.push('/donate/masjid'),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _IslamicToolCard(
              feature: FeatureIcon.zakat,
              title: 'Zakat',
              // No zakat figure exists yet (the calculator is not built), so the
              // tile makes no claim about one — it just says what it does.
              figure: const _ToolFigure.label('Calculate'),
              color: const Color(0xFF0D9488),
              onTap: () => context.push('/insights/zakat'),
            ),
          ),
        ],
      ),
    );
  }

  /// The net of the Deen tab's open debts and loans, from the server, in the
  /// reporting currency: what you owe, or what is owed to you. A skeleton until the
  /// first response; a dash if it failed or couldn't be converted.
  static _ToolFigure _amanaFigure(AmanahSummaryState st) {
    final s = st.summary;
    if (s == null) {
      return st.error != null
          ? const _ToolFigure.value('—', 'net position')
          : const _ToolFigure.loading();
    }
    if (s.incomplete) return const _ToolFigure.value('—', 'net position');
    if (s.net.abs() < 0.005)
      return const _ToolFigure.value('None', 'outstanding');
    final amount = formatCompactAmount(s.net.abs(), s.currency);
    return _ToolFigure.value(amount, s.net < 0 ? 'you owe' : 'owed to you');
  }

  /// Sadaqah given this month, in the reporting currency — sent with every hero
  /// slide, so it doesn't depend on which one is showing. A skeleton while the
  /// summary is in flight; a dash if it failed or couldn't be converted.
  static _ToolFigure _sadaqahFigure(HomeSummaryState st) {
    final m = st.summary.sadaqahThisMonth;
    if (m == null) {
      final inFlight =
          st.isLoading ||
          st.pending.isNotEmpty ||
          (st.lastFetchedAt == null && st.error == null);
      return inFlight
          ? const _ToolFigure.loading()
          : const _ToolFigure.value('—', 'this month');
    }
    if (m.incomplete) return const _ToolFigure.value('—', 'this month');
    final currency = st.summary.currency;
    final value = m.amount == 0
        ? '${currencySymbolFor(currency)}0'
        : formatCompactAmount(m.amount, currency);
    return _ToolFigure.value(value, 'this month');
  }
}

/// What a tool tile's well shows: a skeleton while its figure loads, a figure with
/// its caption, or (for a tool with no figure yet) a label alone.
class _ToolFigure {
  final bool isLoading;
  final String? value;
  final String caption;

  const _ToolFigure.loading() : isLoading = true, value = null, caption = '';
  const _ToolFigure.value(String this.value, this.caption) : isLoading = false;
  const _ToolFigure.label(this.caption) : isLoading = false, value = null;
}

/// A tool on Home: its glyph, its name, and a live figure in a tinted well, so
/// the tile says something before it is tapped.
class _IslamicToolCard extends StatelessWidget {
  final FeatureIcon feature;
  final String title;
  final _ToolFigure figure;
  final Color color;
  final VoidCallback? onTap;

  const _IslamicToolCard({
    required this.feature,
    required this.title,
    required this.figure,
    required this.color,
    this.onTap,
  });

  static TextStyle _valueStyle(Color color) => GoogleFonts.dmMono(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: color,
  );

  static const TextStyle _captionStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final captionStyle = _captionStyle.copyWith(
      color: context.nc.textSecondary,
    );
    return GlassCard(
      onTap: onTap,
      tint: color,
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FeatureGlyph(feature: feature, color: color, size: 34),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
            ),
          ),
          // Soaks up any slack when a neighbour is taller, so wells line up.
          const Spacer(),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.16 : 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            child: figure.isLoading
                // The same two lines a loaded figure occupies, so nothing jumps.
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonText(
                        style: _valueStyle(color),
                        sample: r'$00.0K',
                        color: color,
                        widthFactor: 0.9,
                        minOpacity: 0.18,
                        maxOpacity: 0.4,
                      ),
                      const SizedBox(height: 1),
                      SkeletonText(
                        style: captionStyle,
                        sample: 'owed to you',
                        color: color,
                        widthFactor: 0.8,
                        minOpacity: 0.18,
                        maxOpacity: 0.4,
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A long figure shrinks rather than ellipsising.
                      if (figure.value != null) ...[
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            figure.value!,
                            maxLines: 1,
                            style: _valueStyle(color),
                          ),
                        ),
                        const SizedBox(height: 1),
                      ],
                      Text(
                        figure.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: figure.value != null
                            ? captionStyle
                            : TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: color,
                              ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
