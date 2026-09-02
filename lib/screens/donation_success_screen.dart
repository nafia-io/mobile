import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../utils/currency_format.dart';

/// Full-screen celebration shown after a successful donation. Not a dialog —
/// deliberately a dedicated screen so there's room for a proper staggered
/// entrance, a subtle Islamic geometric backdrop, and a verse on giving.
class DonationSuccessScreen extends StatefulWidget {
  final String masjidName;
  final String fundLabel;
  /// What was actually charged — the donation plus any fee the donor chose to cover.
  /// This is the figure that will appear on their statement, so it is the headline.
  final int amountCents;
  /// The part of [amountCents] the donor added to cover fees, or 0. When non-zero the
  /// card breaks the total down, so "$28.57" is never left looking like the donation.
  final int coveredFeeCents;
  final String currency;
  final bool isRecurring;
  final String? recurringSummary;
  final VoidCallback onDone;

  const DonationSuccessScreen({
    super.key,
    required this.masjidName,
    required this.fundLabel,
    required this.amountCents,
    this.coveredFeeCents = 0,
    this.currency = 'usd',
    required this.isRecurring,
    this.recurringSummary,
    required this.onDone,
  });

  @override
  State<DonationSuccessScreen> createState() => _DonationSuccessScreenState();
}

class _DonationSuccessScreenState extends State<DonationSuccessScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _glow;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..forward();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _entrance.dispose();
    _glow.dispose();
    super.dispose();
  }

  Animation<double> _fade(double start, double end) => CurvedAnimation(
    parent: _entrance,
    curve: Interval(start, end, curve: Curves.easeOutCubic),
  );

  Animation<Offset> _rise(double start, double end) =>
      Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero).animate(
        CurvedAnimation(
          parent: _entrance,
          curve: Interval(start, end, curve: Curves.easeOutCubic),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A1128),
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0A1128),
                    Color(0xFF152C6B),
                    NafiaColors.brand,
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(painter: _IslamicLatticePainter()),
            ),
            SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(28, 32, 28, 16),
                      child: Column(
                        children: [
                          _buildIcon(),
                          const SizedBox(height: 28),
                          FadeTransition(
                            opacity: _fade(0.10, 0.45),
                            child: SlideTransition(
                              position: _rise(0.10, 0.45),
                              child: Column(
                                children: [
                                  Text(
                                    'JAZAKALLAHU KHAIRAN',
                                    style: TextStyle(
                                      color: NafiaColors.gold,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 2.2,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Donation Successful',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          FadeTransition(
                            opacity: _fade(0.25, 0.6),
                            child: SlideTransition(
                              position: _rise(0.25, 0.6),
                              child: _buildSummaryCard(),
                            ),
                          ),
                          const SizedBox(height: 20),
                          FadeTransition(
                            opacity: _fade(0.45, 0.85),
                            child: SlideTransition(
                              position: _rise(0.45, 0.85),
                              child: _buildVerseCard(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          FadeTransition(
                            opacity: _fade(0.6, 1.0),
                            child: _buildDuaLine(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  FadeTransition(
                    opacity: _fade(0.7, 1.0),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
                      child: _buildDoneButton(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIcon() {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_entrance, _glow]),
        builder: (context, _) {
          final entranceT = Curves.elasticOut.transform(
            _fade(0.0, 0.5).value.clamp(0.0, 1.0),
          );
          final glowT = _glow.value;
          return Opacity(
            opacity: _fade(0.0, 0.25).value,
            child: Transform.scale(
              scale: 0.6 + (0.4 * entranceT),
              child: Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [NafiaColors.gold, Color(0xFFE8C468)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: NafiaColors.gold.withValues(
                        alpha: 0.25 + 0.2 * glowT,
                      ),
                      blurRadius: 34 + 14 * glowT,
                      spreadRadius: 2 + 3 * glowT,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Color(0xFF0A1128),
                  size: 56,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        children: [
          Text(
            formatMinorUnits(widget.amountCents, widget.currency),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.isRecurring
                ? (widget.recurringSummary ?? 'Recurring')
                : 'One-time donation',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (widget.coveredFeeCents > 0) ...[
            const SizedBox(height: 6),
            Text(
              '${formatMinorUnits(widget.amountCents - widget.coveredFeeCents, widget.currency)} '
              'to ${widget.masjidName} + '
              '${formatMinorUnits(widget.coveredFeeCents, widget.currency)} fee you covered',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(
              height: 1,
              color: Colors.white.withValues(alpha: 0.14),
            ),
          ),
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.mosque_rounded,
                  color: Colors.white,
                  size: 17,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.masjidName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      widget.fundLabel,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVerseCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: NafiaColors.gold.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            'QUR\'AN · AL-BAQARAH 2:261',
            style: TextStyle(
              color: NafiaColors.gold.withValues(alpha: 0.85),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'مَثَلُ الَّذِينَ يُنفِقُونَ أَمْوَالَهُمْ فِي سَبِيلِ اللَّهِ كَمَثَلِ حَبَّةٍ أَنبَتَتْ سَبْعَ سَنَابِلَ فِي كُلِّ سُنبُلَةٍ مِّائَةُ حَبَّةٍ',
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: NafiaArabicText.style(color: Colors.white, fontSize: 21),
          ),
          const SizedBox(height: 14),
          Text(
            '"The example of those who spend their wealth in the way of Allah is like a seed which grows seven spikes; in each spike is a hundred grains."',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 13,
              fontStyle: FontStyle.italic,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDuaLine() {
    return Column(
      children: [
        Text(
          'اللَّهُمَّ تَقَبَّلْ مِنَّا',
          textDirection: TextDirection.rtl,
          style: NafiaArabicText.style(
            color: NafiaColors.gold,
            fontSize: 17,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'O Allah, accept this from us',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.55),
            fontSize: 12,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }

  Widget _buildDoneButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.onDone,
            child: const Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.mosque_rounded,
                    color: NafiaColors.brand,
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Return to Deen',
                    style: TextStyle(
                      color: NafiaColors.brand,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle repeating 8-pointed star lattice (two overlapping squares), a
/// classic Islamic geometric motif, drawn faintly over the gradient backdrop.
class _IslamicLatticePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    const tile = 68.0;
    final radius = tile * 0.4;
    for (double y = -tile; y < size.height + tile; y += tile) {
      for (double x = -tile; x < size.width + tile; x += tile) {
        _drawEightPointStar(canvas, Offset(x, y), radius, paint);
      }
    }
  }

  void _drawEightPointStar(
    Canvas canvas,
    Offset center,
    double r,
    Paint paint,
  ) {
    final squareA = Path();
    final squareB = Path();
    for (int i = 0; i < 4; i++) {
      final angleA = (pi / 2) * i + pi / 4;
      final angleB = (pi / 2) * i;
      final pa = center + Offset(cos(angleA), sin(angleA)) * r;
      final pb = center + Offset(cos(angleB), sin(angleB)) * r;
      if (i == 0) {
        squareA.moveTo(pa.dx, pa.dy);
        squareB.moveTo(pb.dx, pb.dy);
      } else {
        squareA.lineTo(pa.dx, pa.dy);
        squareB.lineTo(pb.dx, pb.dy);
      }
    }
    squareA.close();
    squareB.close();
    canvas.drawPath(squareA, paint);
    canvas.drawPath(squareB, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
