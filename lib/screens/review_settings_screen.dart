import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/review.dart';
import '../providers/review_provider.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/top_toast.dart';

/// Settings → Transaction review. Three choices and nothing else: *which*
/// transactions are worth a look under "Only ones my rules flag" is decided by
/// rules (their "Flag for review" action), so there is one condition builder in
/// the app rather than a second one here.
class ReviewSettingsScreen extends ConsumerWidget {
  const ReviewSettingsScreen({super.key});

  static const _options = [
    (
      mode: ReviewMode.off,
      icon: Icons.notifications_off_outlined,
      title: 'Off',
      subtitle: 'No review deck, no reminders.',
    ),
    (
      mode: ReviewMode.all,
      icon: Icons.all_inbox_outlined,
      title: 'Every new transaction',
      subtitle: 'Swipe through everything that syncs. A rule can still leave some out.',
    ),
    (
      mode: ReviewMode.rules,
      icon: Icons.bolt_rounded,
      title: 'Only ones my rules flag',
      subtitle: 'Add “Flag for review” to a rule to choose what shows up.',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(reviewModeProvider);
    final remaining = ref.watch(reviewQueueProvider.select((s) => s.remaining));

    Future<void> choose(ReviewMode next) async {
      if (next == mode) return;
      HapticFeedback.selectionClick();
      final ok = await ref.read(reviewModeProvider.notifier).set(next);
      if (!ok && context.mounted) showTopToast(context, message: "Couldn't change that. Try again in a moment.");
    }

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Transaction review'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
            child: Text(
              'When new transactions sync, we’ll send a reminder and you can swipe through them — '
              'fixing a category, adding a note or a tag as you go. Close it any time; '
              'whatever’s left waits on your home screen.',
              style: TextStyle(fontSize: 13.5, height: 1.45, color: context.nc.textSecondary),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: context.nc.surface,
              borderRadius: BorderRadius.circular(18),
              boxShadow: NafiaShadows.card,
            ),
            child: Column(
              children: [
                for (var i = 0; i < _options.length; i++) ...[
                  _OptionRow(
                    icon: _options[i].icon,
                    title: _options[i].title,
                    subtitle: _options[i].subtitle,
                    selected: _options[i].mode == mode,
                    onTap: () => choose(_options[i].mode),
                  ),
                  if (i < _options.length - 1)
                    Divider(height: 1, indent: 60, endIndent: 16, color: context.nc.border),
                ],
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                if (mode == ReviewMode.rules) ...[
                  const SizedBox(height: 16),
                  _LinkRow(
                    icon: Icons.bolt_rounded,
                    title: 'Choose with rules',
                    subtitle: 'Open a rule and set “Flag for review”',
                    onTap: () => context.push('/rules'),
                  ),
                ],
                if (mode.isOn && remaining > 0) ...[
                  const SizedBox(height: 12),
                  _LinkRow(
                    icon: Icons.style_outlined,
                    title: 'Review now',
                    subtitle: '$remaining waiting',
                    onTap: () => context.push('/review'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _OptionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = context.nc.brandAccent;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: selected ? accent.withValues(alpha: 0.12) : context.nc.muted,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 17, color: selected ? accent : context.nc.textMuted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.nc.textMuted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                child: selected
                    ? Icon(Icons.check_circle_rounded, key: const ValueKey(true), color: accent, size: 22)
                    : Icon(Icons.circle_outlined, key: const ValueKey(false), color: context.nc.border, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _LinkRow({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.nc.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: NafiaColors.brand),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.nc.textPrimary)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(fontSize: 12.5, color: context.nc.textMuted)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: context.nc.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
