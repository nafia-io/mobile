import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../models/charity_organization.dart';
import '../../skeleton_text.dart';
import '../../tap_scale_button.dart';
import '../../tax_receipts/tax_receipt_badge.dart';

const _teal = Color(0xFF0D9488);

/// A fund has no picture of its own, so it is drawn as an icon by its kind, tinted the same way a
/// goal's icon badge is.
({Color fg, Color bg}) fundTone(BuildContext context, CharityFund fund) {
  final nc = context.nc;
  return switch (fund.iconKey) {
    'zakat' => (fg: NafiaColors.gold, bg: NafiaColors.gold.withValues(alpha: 0.12)),
    'masjid' => (fg: _teal, bg: _teal.withValues(alpha: 0.10)),
    'community' => (fg: nc.violet, bg: nc.violet.withValues(alpha: 0.10)),
    'food' => (fg: nc.negative, bg: nc.negativeSurface),
    _ => (fg: nc.brandAccent, bg: nc.brandAccent.withValues(alpha: 0.10)),
  };
}

/// The colour a logo-less masjid's monogram is drawn in: stable for a masjid, varied across a list.
({Color fg, Color bg}) _monogramTone(BuildContext context, int id) {
  final nc = context.nc;
  final tones = <Color>[nc.brandAccent, _teal, nc.violet, const Color(0xFF8A6A1C), nc.negative];
  final c = tones[id % tones.length];
  return (fg: c, bg: c.withValues(alpha: 0.11));
}

/// A masjid's logo, or its initials on a tint when it has none (or it fails to load).
class MasjidLogo extends StatelessWidget {
  final int id;
  final String name;
  final String? logoUrl;
  final double size;
  final double radius;
  MasjidLogo({super.key, required CharityOrganization org, this.size = 44, this.radius = 12})
    : id = org.id,
      name = org.name,
      logoUrl = org.logoUrl;

  /// For a masjid known only by id and name (a round-up allocation, say).
  const MasjidLogo.named({
    super.key,
    required this.id,
    required this.name,
    this.logoUrl,
    this.size = 44,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final tone = _monogramTone(context, id);
    final monogram = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(radius)),
      child: Text(
        CharityOrganization.initialsOf(name),
        style: NafiaNumberText.style(fontSize: size * 0.36, color: tone.fg),
      ),
    );
    final url = logoUrl;
    if (url == null || url.isEmpty) return monogram;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CachedNetworkImage(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => monogram,
        errorWidget: (_, _, _) => monogram,
      ),
    );
  }
}

/// Small uppercase label over a group ("NEAREST TO YOU", "FUNDS · 5").
class DonateSectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const DonateSectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: context.nc.textMuted,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// One masjid in the list: logo, name, where it is and how many funds, and, with location, how far.
class MasjidRow extends StatelessWidget {
  final CharityOrganization org;
  final bool selected;
  final bool miles;
  final VoidCallback onTap;
  const MasjidRow({super.key, required this.org, required this.onTap, this.selected = false, this.miles = false});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final distance = org.distanceLabelIn(miles: miles);
    final place = org.placeLabel;
    return Semantics(
      button: true,
      selected: selected,
      label: [org.name, place, ?distance].join(', '),
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(
            color: selected ? nc.brandLight : nc.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            children: [
              MasjidLogo(org: org),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      org.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: nc.textSecondary),
                    ),
                    if (org.taxReceipts != null) ...[
                      const SizedBox(height: 6),
                      Align(alignment: Alignment.centerLeft, child: TaxReceiptBadge.compact(info: org.taxReceipts)),
                    ],
                  ],
                ),
              ),
              if (distance != null) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(color: nc.muted, borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    distance,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: nc.textSecondary),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The same shape as [MasjidRow], pulsing, for the first load.
class MasjidRowSkeleton extends StatelessWidget {
  const MasjidRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        children: [
          const SizedBox(width: 44, height: 44, child: SkeletonPulse(borderRadius: 12)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonText(
                  sample: 'Masjid An-Noor',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: nc.textPrimary),
                ),
                const SizedBox(height: 2),
                SkeletonText(
                  sample: 'Scarborough, ON · 3 funds',
                  style: TextStyle(fontSize: 12, color: nc.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The chosen masjid at the top of the fund question: its banner photo (or a night-sky stand-in)
/// with its logo straddling the photo's lower edge, and under the logo, at the card's full width,
/// the name, the address and a short description. Nothing is read over the photo, and a long name
/// is never squeezed into the space beside the logo.
class MasjidHero extends StatelessWidget {
  final CharityOrganization org;

  /// Null while the profile (banner, description) is still loading.
  final CharityOrganization? profile;
  final bool profileLoading;

  const MasjidHero({super.key, required this.org, required this.profile, this.profileLoading = false});

  static const double bannerHeight = 112;
  static const double _logoSize = 56;
  static const double _logoRing = 3;
  static const double _inset = 16;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final banner = profile?.bannerUrl;
    final Widget art = profileLoading
        ? const SkeletonPulse(borderRadius: 0)
        : (banner == null || banner.isEmpty)
        ? const _NightBanner()
        : CachedNetworkImage(
            imageUrl: banner,
            fit: BoxFit.cover,
            placeholder: (_, _) => const _NightBanner(),
            errorWidget: (_, _, _) => const _NightBanner(),
          );
    final description = profile?.description;
    const logoBox = _logoSize + _logoRing * 2;
    return Container(
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(key: const Key('masjid-hero-banner'), height: bannerHeight, child: art),
                  Padding(
                    // Below the half of the logo that hangs under the photo.
                    padding: const EdgeInsets.fromLTRB(_inset, logoBox / 2 + 12, _inset, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          org.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: NafiaNumberText.style(fontSize: 22, color: nc.textPrimary, height: 1.15),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(Icons.location_on_outlined, size: 15, color: nc.textMuted),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                [org.addressLine1, org.placeLabel].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: nc.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Positioned(
                left: _inset,
                top: bannerHeight - logoBox / 2,
                child: Container(
                  padding: const EdgeInsets.all(_logoRing),
                  decoration: BoxDecoration(
                    color: nc.surface,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: NafiaShadows.card,
                  ),
                  child: MasjidLogo(org: org, size: _logoSize, radius: 15),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: description == null || description.isEmpty
                ? const SizedBox(width: double.infinity, height: 0)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(_inset, 0, _inset, 8),
                    child: _CollapsibleText(description),
                  ),
          ),
        ],
      ),
    );
  }
}

/// A paragraph cut to [collapsedLines] with "Read more" when it runs longer, opening in place.
/// One that fits shows no control at all.
class _CollapsibleText extends StatefulWidget {
  final String text;
  static const collapsedLines = 2;
  const _CollapsibleText(this.text);

  @override
  State<_CollapsibleText> createState() => _CollapsibleTextState();
}

class _CollapsibleTextState extends State<_CollapsibleText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final style = TextStyle(fontSize: 12.5, height: 1.45, color: nc.textSecondary);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _CollapsibleText.collapsedLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Text(
                widget.text,
                key: const Key('masjid-hero-description'),
                maxLines: _expanded || !overflows ? null : _CollapsibleText.collapsedLines,
                // An ellipsis with no line limit can cut the text to a single line.
                overflow: _expanded || !overflows ? TextOverflow.clip : TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (overflows)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: TextButton.styleFrom(
                    foregroundColor: nc.brandAccent,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    minimumSize: const Size(0, 32),
                    textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  child: Text(_expanded ? 'Show less' : 'Read more'),
                ),
              )
            else
              const SizedBox(height: 6),
          ],
        );
      },
    );
  }
}

/// The banner a masjid without a photo gets: the brand night sky with a dome, a minaret and a
/// crescent.
class _NightBanner extends StatelessWidget {
  const _NightBanner();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [NafiaColors.brandDeep, NafiaColors.brand],
        ),
      ),
      child: CustomPaint(painter: _SkylinePainter()),
    );
  }
}

class _SkylinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = Colors.white.withValues(alpha: 0.13);
    final h = size.height;
    final w = size.width;
    // Dome and its hall, right of centre, standing on the bottom edge.
    final domeCx = w * 0.68;
    const domeR = 44.0;
    canvas.drawRect(Rect.fromLTRB(domeCx - domeR, h - 42, domeCx + domeR, h), fill);
    canvas.drawPath(
      Path()
        ..moveTo(domeCx - domeR, h - 42)
        ..arcToPoint(Offset(domeCx + domeR, h - 42), radius: const Radius.circular(domeR)),
      fill,
    );
    // Minarets either side.
    for (final (x, top) in [(w * 0.84, 34.0), (w * 0.51, 66.0)]) {
      canvas.drawRect(Rect.fromLTRB(x - 5, top, x + 5, h), fill);
      canvas.drawPath(
        Path()
          ..moveTo(x - 7, top)
          ..lineTo(x, top - 18)
          ..lineTo(x + 7, top)
          ..close(),
        fill,
      );
    }
    // A few stars and the crescent, top left.
    final star = Paint()..color = Colors.white.withValues(alpha: 0.45);
    for (final (x, y, r) in [(0.2, 0.27, 2.0), (0.34, 0.16, 1.4), (0.11, 0.55, 1.2), (0.42, 0.42, 1.1)]) {
      canvas.drawCircle(Offset(w * x, h * y), r, star);
    }
    final moon = Paint()..color = const Color(0xFFE7C873);
    final c = Offset(w * 0.1, h * 0.26);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: c, radius: 9)),
        Path()..addOval(Rect.fromCircle(center: c + const Offset(4, -3), radius: 8)),
      ),
      moon,
    );
  }

  @override
  bool shouldRepaint(_SkylinePainter oldDelegate) => false;
}

/// One fund: its icon by kind, name, what it is for, and tags (zakat-eligible, another currency,
/// coming soon). Tapping it is the answer; an unavailable one is dimmed and explains on tap.
class FundCard extends StatelessWidget {
  final CharityFund fund;
  final bool selected;

  /// Shown when the fund is in a currency other than the user's own ("In CAD").
  final String? currencyNote;

  /// Why a payable fund can't be picked here ("Already added"); dims it like an unavailable one.
  final String? unavailableNote;
  final VoidCallback onTap;

  const FundCard({
    super.key,
    required this.fund,
    required this.onTap,
    this.selected = false,
    this.currencyNote,
    this.unavailableNote,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final tone = fundTone(context, fund);
    final available = fund.chargesEnabled && unavailableNote == null;
    final tags = <(String, Color, Color)>[
      if (fund.isZakat) ('Zakat-eligible', NafiaColors.gold.withValues(alpha: 0.14), const Color(0xFF8A6A1C)),
      if (currencyNote != null) (currencyNote!, nc.muted, nc.textSecondary),
      if (!available) (unavailableNote ?? 'Coming soon', nc.muted, nc.textSecondary),
    ];
    return Semantics(
      button: true,
      selected: selected,
      enabled: available,
      label: [fund.label, fund.description, for (final t in tags) t.$1].join('. '),
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: available ? 1 : 0.55,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: selected ? nc.brandLight : nc.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: NafiaShadows.card,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(14)),
                  child: Icon(fund.icon, size: 21, color: tone.fg),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fund.label,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: nc.textPrimary),
                      ),
                      if (fund.description.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(fund.description, style: TextStyle(fontSize: 12.5, height: 1.4, color: nc.textSecondary)),
                      ],
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final (label, bg, fg) in tags)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
                                child: Text(
                                  label,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
