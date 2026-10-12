import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../models/tax_receipt.dart';
import '../utils/currency_format.dart';
import '../widgets/donations/donate/donate_parts.dart' show MasjidLogo;
import '../widgets/donations/success/seven_spikes.dart';
import '../widgets/islamic_lattice_background.dart';
import '../widgets/tax_receipts/country_flag.dart';

/// What the donor sees after a gift goes through.
///
/// One picture, taken from the verse the screen already carries (Al-Baqarah 2:261): a seed falls,
/// lands, and grows seven spikes with a hundred grains in each ([SevenSpikesPainter]). Everything
/// else arrives on the same clock, so the screen reads as one unfolding rather than a stack of fades:
/// the title, the amount counting up to exactly what was charged, the charity, the tax-receipt line
/// (only when the charity gives one) and the verse. Figma: "Donation success redesign".
///
///  * Tapping anywhere skips ahead to the finished screen.
///  * With reduced motion it is simply the finished screen, with no haptics.
///  * Haptics only — no sound.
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

  /// For the charity's logo; the monogram is drawn when there is none.
  final int? charityId;
  final String? logoUrl;

  /// Whether this charity gives a tax receipt (and for which country). Null or unavailable draws no
  /// receipt line: the screen only says what is true of this gift.
  final TaxReceiptInfo? taxReceipt;

  /// Opens the donor's receipts. The secondary action only appears when a receipt is coming.
  final VoidCallback? onViewReceipts;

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
    this.charityId,
    this.logoUrl,
    this.taxReceipt,
    this.onViewReceipts,
  });

  @override
  State<DonationSuccessScreen> createState() => _DonationSuccessScreenState();
}

class _DonationSuccessScreenState extends State<DonationSuccessScreen> with TickerProviderStateMixin {
  static const double _total = SevenSpikesTimeline.total;

  late final AnimationController _intro;
  late final AnimationController _ambient;

  late final Animation<double> _eyebrow = _beat(0.30, 0.85);
  late final Animation<double> _title = _beat(0.50, 1.10);
  late final Animation<double> _dua = _beat(0.90, 1.40);
  late final Animation<double> _card = _beat(0.70, 1.30);
  late final Animation<double> _count = _beat(0.70, 2.00);
  late final Animation<double> _charity = _beat(1.20, 1.70);
  late final Animation<double> _receipt = _beat(1.70, 2.30);
  late final Animation<double> _check = _beat(2.80, 3.30, Curves.easeOutBack);
  late final Animation<double> _verseLabel = _beat(3.00, 3.40);
  late final Animation<double> _verseWipe = _beat(3.10, 4.00, Curves.easeInOutCubic);
  late final Animation<double> _verseTranslation = _beat(3.70, 4.30);
  late final Animation<double> _actions = _beat(0.70, 1.20);

  /// Seconds at which a haptic fires, in order.
  late final List<(double, _Haptic)> _haptics = [
    (SevenSpikesTimeline.seedLands, _Haptic.medium),
    for (var j = 0; j < SevenSpikesTimeline.stemCount; j++) (SevenSpikesTimeline.stemStartAt(j), _Haptic.selection),
    (3.45, _Haptic.success),
  ];
  int _nextHaptic = 0;
  bool _skipping = false;
  bool _started = false;
  bool _reduce = false;

  Animation<double> _beat(double from, double to, [Curve curve = Curves.easeOutCubic]) => CurvedAnimation(
    parent: _intro,
    curve: Interval(from / _total, to / _total, curve: curve),
  );

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_total * 1000).round()),
    );
    _ambient = AnimationController(vsync: this, duration: const Duration(seconds: 8));
    _intro.addListener(_fireHaptics);
    _intro.addStatusListener((s) {
      if (s == AnimationStatus.completed && !_reduce && !_ambient.isAnimating) _ambient.repeat();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) {
      _nextHaptic = _haptics.length; // no haptics either: nothing is happening
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _ambient.dispose();
    super.dispose();
  }

  void _fireHaptics() {
    final seconds = _intro.value * _total;
    while (_nextHaptic < _haptics.length && seconds >= _haptics[_nextHaptic].$1) {
      final haptic = _haptics[_nextHaptic].$2;
      _nextHaptic++;
      if (_skipping) continue;
      switch (haptic) {
        case _Haptic.medium:
          HapticFeedback.mediumImpact();
        case _Haptic.selection:
          HapticFeedback.selectionClick();
        case _Haptic.success:
          HapticFeedback.successNotification();
      }
    }
  }

  /// A tap anywhere runs the rest of the entrance in a blink instead of making the donor wait.
  void _skip(PointerDownEvent _) {
    if (!_intro.isAnimating || _skipping) return;
    _skipping = true;
    _intro.animateTo(1, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
  }

  Animation<Offset> _rise(Animation<double> a, [double dy = 0.10]) =>
      Tween<Offset>(begin: Offset(0, dy), end: Offset.zero).animate(a);

  @override
  Widget build(BuildContext context) {
    final charged = formatMinorUnits(widget.amountCents, widget.currency);
    final receipt = widget.taxReceipt?.available == true ? widget.taxReceipt : null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _skip,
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
                    colors: [Color(0xFF0A1128), Color(0xFF152C6B), NafiaColors.brand],
                  ),
                ),
              ),
              const Positioned.fill(child: CustomPaint(painter: IslamicLatticePainter())),
              SafeArea(
                child: Column(
                  children: [
                    Expanded(child: LayoutBuilder(builder: (context, c) => _content(context, c, charged, receipt))),
                    FadeTransition(
                      opacity: _actions,
                      child: SlideTransition(position: _rise(_actions, 0.25), child: _actionsBar()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Heights at a text scale of 1, measured from the Figma frames. They only decide how much of the
  // optional furniture fits and how tall the picture can be; the FittedBox below is the safety net
  // that keeps this screen from ever scrolling or overflowing.
  static const double _headingH = 70;
  static const double _duaH = 26;
  static const double _cardH = 177;
  static const double _feeLineH = 18;
  static const double _receiptRowH = 65;
  static const double _verseArabicH = 111;
  static const double _verseTranslationH = 64;
  static const double _gaps = 34;
  static const double _artMin = 110;
  static const double _artMax = 290;
  static const double _artComfortable = 190;

  /// Everything on one page, with no scrolling: the picture takes whatever height is left, and the
  /// verse's translation gives way before the picture gets small.
  Widget _content(BuildContext context, BoxConstraints c, String charged, TaxReceiptInfo? receipt) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
    final showDua = c.maxHeight >= 560;
    final card = (_cardH + (widget.coveredFeeCents > 0 ? _feeLineH : 0) + (receipt != null ? _receiptRowH : 0)) * scale;
    final fixed = (_headingH + (showDua ? _duaH : 0) + _verseArabicH) * scale + card + _gaps;
    final room = c.maxHeight - 16 - fixed;
    final showTranslation = room - _verseTranslationH * scale >= _artComfortable;
    final artHeight = (showTranslation ? room - _verseTranslationH * scale : room).clamp(_artMin, _artMax);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: c.maxWidth - 48,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: SizedBox(
                  height: artHeight,
                  width: double.infinity,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: SevenSpikesPainter(intro: _intro, ambient: _ambient),
                    ),
                  ),
                ),
              ),
              _heading(showDua: showDua),
              const SizedBox(height: 18),
              FadeTransition(
                opacity: _card,
                child: SlideTransition(position: _rise(_card), child: _giftCard(charged, receipt)),
              ),
              const SizedBox(height: 16),
              _verse(showTranslation: showTranslation),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading({required bool showDua}) {
    return Semantics(
      container: true,
      header: true,
      label: 'Donation successful',
      child: ExcludeSemantics(
        child: Column(
          children: [
            AnimatedBuilder(
              animation: _eyebrow,
              builder: (_, _) => Opacity(
                opacity: _eyebrow.value,
                child: Text(
                  'JAZAKALLAHU KHAIRAN',
                  style: TextStyle(
                    color: NafiaColors.gold,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 5.0 - 2.8 * _eyebrow.value,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            FadeTransition(
              opacity: _title,
              child: SlideTransition(
                position: _rise(_title, 0.18),
                child: Text(
                  'Your gift is given.',
                  textAlign: TextAlign.center,
                  style: NafiaNumberText.style(fontSize: 34, color: Colors.white, height: 1.1, letterSpacing: -0.4),
                ),
              ),
            ),
            if (showDua) ...[
              const SizedBox(height: 8),
              FadeTransition(
                opacity: _dua,
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      'اللَّهُمَّ تَقَبَّلْ مِنَّا',
                      textDirection: TextDirection.rtl,
                      style: NafiaArabicText.style(color: NafiaColors.gold, fontSize: 15, height: 1.4),
                    ),
                    Text(
                      '·  O Allah, accept this from us',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 12.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _giftCard(String charged, TaxReceiptInfo? receipt) {
    final subtitle = widget.isRecurring ? (widget.recurringSummary ?? 'Recurring') : 'One-time donation';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        children: [
          // The figure counts up and lands exactly on what was charged.
          Semantics(
            label: '$charged $subtitle',
            excludeSemantics: true,
            child: AnimatedBuilder(
              animation: _count,
              builder: (_, _) => Text(
                formatMinorUnits((widget.amountCents * _count.value).round(), widget.currency),
                key: const Key('success-amount'),
                style: NafiaNumberText.style(
                  fontSize: 46,
                  color: Colors.white,
                  letterSpacing: -0.8,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13, fontWeight: FontWeight.w600),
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
          _rule(),
          FadeTransition(
            opacity: _charity,
            child: Row(
              children: [
                MasjidLogo.named(
                  id: widget.charityId ?? 0,
                  name: widget.masjidName,
                  logoUrl: widget.logoUrl,
                  size: 40,
                  radius: 12,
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
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        widget.fundLabel,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (receipt != null) ...[
            _rule(),
            FadeTransition(
              opacity: _receipt,
              child: InkWell(
                key: const Key('success-view-receipts'),
                borderRadius: BorderRadius.circular(12),
                onTap: widget.onViewReceipts,
                child: Row(
                  key: const Key('success-receipt'),
                  children: [
                    CountryFlag(country: receipt.country, width: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            receipt.receiptKind.replaceFirst('donation ', 'tax '),
                            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Emailed to you · saved in Sadaqah',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.62), fontSize: 12, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    AnimatedBuilder(
                      animation: _check,
                      builder: (_, _) => Transform.scale(
                        scale: _check.value.clamp(0.0, 1.4),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: NafiaColors.gold),
                          child: const Icon(Icons.check_rounded, size: 15, color: Color(0xFF0A1128)),
                        ),
                      ),
                    ),
                    if (widget.onViewReceipts != null)
                      Icon(Icons.chevron_right_rounded, size: 20, color: Colors.white.withValues(alpha: 0.6)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _rule() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Divider(height: 1, color: Colors.white.withValues(alpha: 0.14)),
  );

  /// The verse, set on the background rather than boxed, and revealed in the direction it is read.
  Widget _verse({required bool showTranslation}) {
    return Column(
      children: [
        FadeTransition(
          opacity: _verseLabel,
          child: Text(
            'QUR\'AN · AL-BAQARAH 2:261',
            style: TextStyle(
              color: NafiaColors.gold.withValues(alpha: 0.9),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
            ),
          ),
        ),
        const SizedBox(height: 8),
        AnimatedBuilder(
          animation: _verseWipe,
          builder: (_, child) {
            final v = _verseWipe.value;
            return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
                stops: [(v * 1.25 - 0.25).clamp(0.0, 1.0), (v * 1.25).clamp(0.0, 1.0)],
                colors: const [Colors.white, Colors.transparent],
              ).createShader(rect),
              child: child,
            );
          },
          child: Text(
            'مَثَلُ الَّذِينَ يُنفِقُونَ أَمْوَالَهُمْ فِي سَبِيلِ اللَّهِ كَمَثَلِ حَبَّةٍ أَنبَتَتْ سَبْعَ سَنَابِلَ فِي كُلِّ سُنبُلَةٍ مِّائَةُ حَبَّةٍ',
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: NafiaArabicText.style(color: Colors.white, fontSize: 18, height: 1.55),
          ),
        ),
        if (showTranslation) ...[
          const SizedBox(height: 10),
          FadeTransition(
            opacity: _verseTranslation,
            child: Text(
              '"The example of those who spend their wealth in the way of Allah is like a seed which grows seven spikes; in each spike is a hundred grains."',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 13,
                fontStyle: FontStyle.italic,
                height: 1.4,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _actionsBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 56,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 20, offset: const Offset(0, 8)),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const Key('success-done'),
                  borderRadius: BorderRadius.circular(18),
                  onTap: widget.onDone,
                  child: const Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.mosque_rounded, color: NafiaColors.brand, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Return to Deen',
                          style: TextStyle(color: NafiaColors.brand, fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _Haptic { medium, selection, success }
