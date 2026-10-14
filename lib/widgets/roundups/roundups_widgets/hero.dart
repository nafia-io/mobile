part of '../roundups_widgets.dart';

/// A card above the hero for what needs saying this month, with its one action.
class _Notice extends StatelessWidget {
  final bool visible;
  final IconData icon;
  final _Tone tone;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;
  final String? secondaryAction;
  final VoidCallback? onSecondary;

  const _Notice({
    super.key,
    required this.visible,
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
    this.secondaryAction,
    this.onSecondary,
  });

  Widget _button(BuildContext context, String label, VoidCallback? onPressed) =>
      TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(48, 40),
          tapTargetSize: MaterialTapTargetSize.padded,
          alignment: Alignment.centerLeft,
          foregroundColor: context.nc.brandAccent,
          disabledForegroundColor: context.nc.textMuted,
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final (fg, bg) = tone == _Tone.warning
        ? (nc.warning, nc.warningSurface)
        : (nc.brandAccent, nc.brandLight);
    return AnimatedBanner(
      visible: visible,
      margin: const EdgeInsets.only(bottom: 12),
      child: CreateCard(
        radius: 16,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 18, color: fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: nc.textSecondary,
                    ),
                  ),
                  if (action != null)
                    Row(
                      children: [
                        _button(context, action!, onAction),
                        if (secondaryAction != null) ...[
                          const SizedBox(width: 20),
                          _button(context, secondaryAction!, onSecondary),
                        ],
                      ],
                    )
                  else
                    const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// This month on the brand gradient: what has been rounded up, when it is charged, and a bar to the
/// minimum with the one sentence that matters.
class RoundUpsHero extends StatelessWidget {
  final RoundUpsOverview overview;
  final VoidCallback? onTap;
  const RoundUpsHero({super.key, required this.overview, this.onTap});

  @override
  Widget build(BuildContext context) {
    final o = overview;
    final start = o.accrualPeriodStartDate ?? DateTime.now();
    final next = o.nextChargeDate;
    final reporting = o.accumulatedTotalCents > 0
        ? o.accumulatedReportingLabel
        : null;
    final minimum = o.minimumTransferCents <= 0 ? 1 : o.minimumTransferCents;
    final toMinimum = (o.accumulatedTotalCents / minimum).clamp(0.0, 1.0);
    final card = BrandHeroCard(
      child: Column(
        key: const Key('roundups-hero'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: HeroLabel(
                  'This month · ${DateFormat('MMMM').format(start)}',
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                o.accumulatedLabel,
                key: const Key('roundups-hero-figure'),
                style: heroFigureStyle,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  reporting ?? 'so far',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: HeroStat(
                  label: 'Next charge',
                  value: next == null ? 'Not set' : _day(next),
                  color: const Color(0xFFD9C773),
                ),
              ),
              const HeroStatDivider(),
              Expanded(
                child: HeroStat(
                  label: 'Purchases',
                  value: '${o.history.length}',
                  color: Colors.white,
                ),
              ),
              const HeroStatDivider(),
              Expanded(
                child: HeroStat(
                  label: 'Accounts',
                  value: '${o.selectedAccounts.length}',
                  color: const Color(0xFF8CE5CC),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              width: double.infinity,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  GrowingFraction(
                    fraction: toMinimum,
                    builder: (_, v) => FractionallySizedBox(
                      key: const Key('roundups-hero-minimum'),
                      alignment: Alignment.centerLeft,
                      widthFactor: v,
                      heightFactor: 1,
                      child: ColoredBox(
                        color: o.skipNextCharge
                            ? Colors.white.withValues(alpha: 0.45)
                            : const Color(0xFFD9C773),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            roundUpsHeroCaption(o),
            key: const Key('roundups-hero-caption'),
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return card;
    return Semantics(
      button: true,
      hint: 'Shows where this month’s round-ups came from',
      child: TapScaleButton(onTap: onTap, child: card),
    );
  }
}

const _kSectionLabelHeight = 24.0;

/// One height for every section label, so every section's gaps match.
class _SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const _SectionLabel(this.text, {this.trailing});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _kSectionLabelHeight,
    child: DonateSectionLabel(text, trailing: trailing),
  );
}
