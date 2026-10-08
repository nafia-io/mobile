import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../models/goal.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../tap_scale_button.dart';
import 'create_widgets.dart';

/// Question 1: what kind of goal. Two banner cards; tapping one is the answer, so the flow moves on
/// at once ([onPicked]) and there is no Continue button on this screen.
///
/// Unlike the other questions this one **fills its page**: the cards share whatever height is left
/// under the heading and above the footnote, so a phone shows the whole question with nothing to
/// scroll. Only a screen too short for that (a small phone, a large text size) falls back to a
/// scrolling page at the least height the cards can be read at.
class GoalTypeStep extends ConsumerWidget {
  final VoidCallback onPicked;
  const GoalTypeStep({super.key, required this.onPicked});

  /// The least banner above a card's words that still reads as a picture.
  static const double _minBanner = 96;

  /// Height of [text] set in [style] at [width], at the user's text size and in the app's own font.
  static double _measure(BuildContext context, String text, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    return painter.height;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(goalDraftProvider.notifier);
    final nc = context.nc;
    const saveBody = 'A Hajj fund, a home deposit, an emergency cushion. Nafia shows what to put aside each month.';
    const payBody = 'Settle an Amana debt by a date. Payments you make are recorded on the debt for you.';
    const note = 'Debts come first: what you owe is set aside before savings.';

    Widget content(double least) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CreateHeading(
          title: 'What kind of goal?',
          subtitle: 'Tap one and we’ll take it from there.',
        ),
        const SizedBox(height: 20),
        Expanded(
          child: _TypeCard(
            key: const Key('goal-type-save'),
            banner: 'assets/illustrations/goals/kind_save.jpg',
            title: 'Save for something',
            body: saveBody,
            tags: const ['Monthly plan', 'Pick your accounts'],
            onTap: () {
              notifier.setType(GoalType.save);
              onPicked();
            },
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: _TypeCard(
            key: const Key('goal-type-paydown'),
            banner: 'assets/illustrations/goals/kind_paydown.jpg',
            title: 'Pay down a debt',
            body: payBody,
            tags: const ['Linked to Amana', 'Due date'],
            onTap: () {
              notifier.setType(GoalType.paydown);
              onPicked();
            },
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            note,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: nc.textMuted),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: LayoutBuilder(
        builder: (context, box) {
          // The least this page can be laid out in without a card's words not fitting on it: the
          // heading, the gaps, the footnote and two cards, each its words plus the least banner.
          final inner = box.maxWidth - 2 * _TypeCard.padH;
          final words = [
            for (final (title, body) in [('Save for something', saveBody), ('Pay down a debt', payBody)])
              _measure(context, title, _TypeCard.titleStyle, inner) + 5 +
                  _measure(context, body, _TypeCard.bodyStyle, inner) + 12 +
                  _TypeCard.pillsHeight(context) + _TypeCard.padTop + _TypeCard.padBottom,
          ];
          final heading = _measure(context, 'What kind of goal?', NafiaNumberText.style(fontSize: 30, color: nc.textPrimary, height: 1.15), box.maxWidth) +
              6 + _measure(context, 'Tap one and we’ll take it from there.', const TextStyle(fontSize: 13, height: 1.45), box.maxWidth);
          final foot = 16 + _measure(context, note, const TextStyle(fontSize: 12), box.maxWidth);
          final card = _minBanner + (words[0] > words[1] ? words[0] : words[1]);
          final least = heading + 20 + 14 + foot + 2 * card;
          return box.maxHeight >= least
              ? content(least)
              : SingleChildScrollView(child: SizedBox(height: least, child: content(least)));
        },
      ),
    );
  }
}

/// One kind of goal: a banner picture, blurred and darkened so the words on it are what is looked
/// at, with its name and what it means over the bottom of it. No border and no selected state —
/// tapping it is the answer and the next question slides in — only the app's own press (the card
/// sinks a little under the finger, [TapScaleButton]).
///
/// The words are white on a navy wash over the blurred picture; the wash is what keeps them legible
/// whatever the photo is (measured: at least 6.5:1 behind the text on both banners).
class _TypeCard extends StatelessWidget {
  final String banner;
  final String title;
  final String body;
  final List<String> tags;
  final VoidCallback onTap;

  const _TypeCard({
    super.key,
    required this.banner,
    required this.title,
    required this.body,
    required this.tags,
    required this.onTap,
  });

  static const _wash = Color(0xFF0A1128);

  /// The words' own measure, shared with [GoalTypeStep] so the page knows how little height a card can have.
  static const double padH = 20;
  static const double padTop = 16;
  static const double padBottom = 20;
  static const titleStyle = TextStyle(fontSize: 21, fontWeight: FontWeight.w700);
  static const bodyStyle = TextStyle(fontSize: 13, height: 1.45);

  /// One row of pills, or two when the text is large enough that they would not fit on one.
  static double pillsHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1.0) > 1.15 ? 22 * 1.4 * 2 + 6 : 22 * 1.4;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: title,
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: _wash,
            borderRadius: BorderRadius.circular(22),
            boxShadow: NafiaShadows.card,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6, tileMode: TileMode.clamp),
                child: Image.asset(
                  banner,
                  key: Key('$banner#image'),
                  fit: BoxFit.cover,
                  // Decoded at about the size it is shown at (3x), not at the file's full size.
                  cacheWidth: 1100,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
              ),
              // Light at the top, where there are no words, darker under them.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_wash.withValues(alpha: 0.28), _wash.withValues(alpha: 0.62)],
                    stops: const [0.0, 0.65],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(padH, padTop, padH, padBottom),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: titleStyle.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      body,
                      style: bodyStyle.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in tags)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              t,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                            ),
                          ),
                      ],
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
}
