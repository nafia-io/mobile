import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../config/theme.dart';
import '../models/goal.dart';

/// The accent a goal icon is drawn in. Five, shared with the Figma "Goal icon badge" set; the
/// teal is not a theme token elsewhere in the app, so it lives here.
enum GoalTone {
  brand,
  violet,
  gold,
  teal,
  red;

  Color color(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final nc = context.nc;
    switch (this) {
      case GoalTone.brand:
        return nc.brandAccent;
      case GoalTone.violet:
        return nc.violet;
      case GoalTone.gold:
        return NafiaColors.gold;
      case GoalTone.teal:
        return dark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
      case GoalTone.red:
        return nc.negative;
    }
  }
}

/// What a goal can be *for*, as a picture. 24 glyphs in two groups, because the picker has two
/// tabs: ten Islamic (the Kaaba for Hajj, the ram for Qurbani, a well for sadaqah jariyah, the
/// fanous for Ramadan…) and fourteen everyday ones.
///
/// The SVGs live in `assets/icons/goals/` and are **generated** by `tool/generate_goal_icons.py`
/// (the same script imports them into the "Goals redesign" Figma page) — regenerate rather than
/// editing one by hand. The wire value is [slug]; the server accepts exactly the slugs in
/// `api/.../service/GoalIcons.kt`, and `goal_icon_test.dart` fails if the two lists drift. A slug
/// this build does not know (a newer server) is not an error: [fromSlug] returns null and the goal
/// shows its emoji instead.
enum GoalIcon {
  hajj('hajj', 'Hajj', 'Hajj fund', GoalTone.brand, islamic: true),
  umrah('umrah', 'Umrah', 'Umrah fund', GoalTone.brand, islamic: true),
  nikah('nikah', 'Nikah', 'Nikah & mahr', GoalTone.violet, islamic: true),
  qurbani('qurbani', 'Qurbani', 'Qurbani', GoalTone.gold, islamic: true),
  zakat('zakat', 'Zakat', 'Zakat', GoalTone.teal, islamic: true),
  waqf('waqf', 'Waqf', 'Waqf & sadaqah jariyah', GoalTone.teal, islamic: true),
  masjid('masjid', 'Masjid', 'Masjid donation', GoalTone.brand, islamic: true),
  eid('eid', 'Eid', 'Eid & Ramadan', GoalTone.gold, islamic: true),
  newborn('newborn', 'Newborn', 'Aqiqah & new baby', GoalTone.violet, islamic: true),
  quran('quran', 'Quran', 'Islamic studies', GoalTone.gold, islamic: true),
  emergency('emergency', 'Emergency', 'Emergency fund', GoalTone.red),
  home('home', 'Home', 'Home', GoalTone.brand),
  car('car', 'Car', 'Car', GoalTone.teal),
  education('education', 'Education', 'Education', GoalTone.violet),
  travel('travel', 'Travel', 'Trip', GoalTone.teal),
  business('business', 'Business', 'Business', GoalTone.gold),
  retirement('retirement', 'Retirement', 'Retirement', GoalTone.teal),
  health('health', 'Health', 'Health', GoalTone.red),
  tech('tech', 'Tech', 'New device', GoalTone.brand),
  family('family', 'Family', 'Family', GoalTone.violet),
  debtFree('debt_free', 'Debt-free', 'Debt-free', GoalTone.teal),
  rainyDay('rainy_day', 'Rainy day', 'Rainy-day fund', GoalTone.brand),
  savings('savings', 'Savings', 'Savings', GoalTone.gold),
  gold('gold', 'Gold', 'Gold', GoalTone.gold);

  const GoalIcon(
    this.slug,
    this.label,
    this.suggestedName,
    this.tone, {
    this.islamic = false,
  });

  /// The wire value, and the SVG's file name.
  final String slug;

  /// What the picker calls it.
  final String label;

  /// Fills the name field when this icon is picked and the field is still empty.
  final String suggestedName;
  final GoalTone tone;
  final bool islamic;

  String get asset => 'assets/icons/goals/$slug.svg';

  static GoalIcon? fromSlug(String? slug) {
    if (slug == null) return null;
    for (final i in values) {
      if (i.slug == slug) return i;
    }
    return null;
  }

  static List<GoalIcon> get islamicIcons => [
    for (final i in values)
      if (i.islamic) i,
  ];

  static List<GoalIcon> get everydayIcons => [
    for (final i in values)
      if (!i.islamic) i,
  ];
}

/// A [GoalIcon] drawn in [color]. Decorative: whatever it sits beside carries the label.
class GoalGlyph extends StatelessWidget {
  final GoalIcon icon;
  final Color color;
  final double size;

  const GoalGlyph({
    super.key,
    required this.icon,
    required this.color,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    icon.asset,
    width: size,
    height: size,
    theme: SvgTheme(currentColor: color),
    excludeFromSemantics: true,
  );
}

/// A goal's picture on a flat, quiet tint of its own accent — the Figma "Goal icon badge". A goal
/// with no (or an unknown) icon shows its emoji on a neutral plate instead, so goals made before
/// icons existed still read.
class GoalIconBadge extends StatelessWidget {
  final GoalIcon? icon;
  final String? emoji;
  final double size;

  const GoalIconBadge({super.key, this.icon, this.emoji, this.size = 44});

  /// The badge for [goal]: its icon, or its emoji when it has none this build knows.
  factory GoalIconBadge.forGoal(Goal goal, {Key? key, double size = 44}) =>
      GoalIconBadge(
        key: key,
        icon: GoalIcon.fromSlug(goal.icon),
        emoji: goal.emoji,
        size: size,
      );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final icon = this.icon;
    final radius = BorderRadius.circular(size * 0.32);
    if (icon == null) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.nc.brandLight,
          borderRadius: radius,
        ),
        child: Text(
          (emoji == null || emoji!.isEmpty) ? '🎯' : emoji!,
          style: TextStyle(fontSize: size * 0.5),
        ),
      );
    }
    final color = icon.tone.color(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.16 : 0.10),
        borderRadius: radius,
      ),
      child: GoalGlyph(icon: icon, color: color, size: size * 0.54),
    );
  }
}
