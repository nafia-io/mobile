part of '../delete_account_screen.dart';

// ── Page 2 · Why are you leaving? ──────────────────────────────────────────

class _WhyLeaving extends StatelessWidget {
  const _WhyLeaving({
    super.key,
    required this.selected,
    required this.onToggle,
    required this.comment,
    required this.onSignOutInstead,
    required this.countdown,
    required this.seconds,
    required this.deleting,
    required this.onDelete,
    required this.onKeep,
  });

  final Set<DeletionReason> selected;
  final ValueChanged<DeletionReason>? onToggle;
  final TextEditingController comment;
  final VoidCallback onSignOutInstead;
  final AnimationController countdown;
  final int seconds;
  final bool deleting;
  final VoidCallback onDelete;
  final VoidCallback? onKeep;

  static bool _answers(DeletionReason r) =>
      r == DeletionReason.takingABreak || r == DeletionReason.privacy;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          // The list fades out above the actions instead of ending on a hard
          // edge against the sky.
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => _fadeAtBottom.createShader(rect),
            child: ListView(
              key: const ValueKey('delete-account-list'),
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
              children: [
                const Text('ONE LAST THING', style: OnboardingText.eyebrow),
                const SizedBox(height: 10),
                Text(
                  'Why are you leaving?',
                  style: OnboardingText.headline(fontSize: 30),
                ),
                const SizedBox(height: 10),
                Text(
                  'Your answer is anonymous, and it helps us make Nafia better. '
                  'Choose any that apply.',
                  style: OnboardingText.subtitle,
                ),
                const SizedBox(height: 22),
                for (final r in DeletionReason.values) ...[
                  _ReasonTile(
                    reason: r,
                    selected: selected.contains(r),
                    onTap: onToggle == null ? null : () => onToggle!(r),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: selected.contains(r) && _answers(r)
                        ? Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: _Answer(
                              reason: r,
                              onSignOutInstead: onSignOutInstead,
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  const SizedBox(height: 8),
                ],
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: selected.isEmpty
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: TextField(
                            key: const ValueKey('deletion-comment'),
                            controller: comment,
                            minLines: 3,
                            maxLines: 5,
                            maxLength: 1000,
                            textCapitalization: TextCapitalization.sentences,
                            cursorColor: OnboardingText.goldOnBlue,
                            style: _soft(15, alpha: 1),
                            decoration: InputDecoration(
                              hintText: 'Anything you’d like to tell us?',
                              hintStyle: _soft(15, alpha: 0.6),
                              counterText: '',
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.08),
                              contentPadding: const EdgeInsets.all(14),
                              border: _fieldBorder(0.18),
                              enabledBorder: _fieldBorder(0.18),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(
                                  color: OnboardingText.goldOnBlue,
                                  width: 1.4,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: Column(
            children: [
              _CountdownDeleteButton(
                countdown: countdown,
                seconds: seconds,
                deleting: deleting,
                onPressed: onDelete,
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: onKeep,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                ),
                child: const Text(
                  'Keep my account',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static OutlineInputBorder _fieldBorder(double alpha) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: Colors.white.withValues(alpha: alpha)),
  );
}

class _ReasonTile extends StatelessWidget {
  const _ReasonTile({
    required this.reason,
    required this.selected,
    required this.onTap,
  });

  final DeletionReason reason;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const gold = OnboardingText.goldOnBlue;
    return Semantics(
      checked: selected,
      button: true,
      label: reason.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: selected
                ? gold.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? gold : Colors.white.withValues(alpha: 0.18),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                reason.icon,
                size: 20,
                color: selected ? gold : Colors.white.withValues(alpha: 0.75),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  reason.label,
                  style: _soft(
                    15,
                    alpha: 1,
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? gold : Colors.transparent,
                  border: Border.all(
                    color: selected
                        ? gold
                        : Colors.white.withValues(alpha: 0.55),
                    width: 1.6,
                  ),
                ),
                child: AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  child: const Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: NafiaColors.brandDeep,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What Nafia says back to a reason, right under it.
class _Answer extends StatelessWidget {
  const _Answer({required this.reason, required this.onSignOutInstead});

  final DeletionReason reason;
  final VoidCallback onSignOutInstead;

  @override
  Widget build(BuildContext context) {
    final breakNote = reason == DeletionReason.takingABreak;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      decoration: _glass(tint: OnboardingText.goldOnBlue, radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6, bottom: 6),
            child: Text(
              breakNote
                  ? 'Taking a break? You can sign out instead — everything '
                        'stays just as you left it, ready when you are.'
                  : 'Nafia’s bank access is read-only — it can never move '
                        'your money — and we never sell your data.',
              style: _soft(13.5, alpha: 0.92),
            ),
          ),
          if (breakNote)
            TextButton.icon(
              onPressed: onSignOutInstead,
              style: TextButton.styleFrom(
                foregroundColor: OnboardingText.goldOnBlue,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(44, 40),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text(
                'Sign out instead',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Delete my account", locked behind a ring that empties over [seconds]; it
/// unlocks in place — the ring gives way to the bin and the pill turns red.
class _CountdownDeleteButton extends StatelessWidget {
  const _CountdownDeleteButton({
    required this.countdown,
    required this.seconds,
    required this.deleting,
    required this.onPressed,
  });

  final AnimationController countdown;
  final int seconds;
  final bool deleting;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: countdown,
      builder: (context, _) {
        final ready = countdown.isCompleted;
        final left = ((1 - countdown.value) * seconds).ceil().clamp(1, seconds);
        final ink = ready
            ? _kDangerOnNight
            : Colors.white.withValues(alpha: 0.7);
        final Widget trailing = deleting
            ? const SizedBox.square(
                key: ValueKey('deleting'),
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: _kDangerOnNight,
                ),
              )
            : ready
            ? const Icon(
                Icons.delete_outline_rounded,
                key: ValueKey('ready'),
                size: 20,
                color: _kDangerOnNight,
              )
            : SizedBox.square(
                key: const ValueKey('ring'),
                dimension: 24,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: 1 - countdown.value,
                      strokeWidth: 2.2,
                      color: Colors.white.withValues(alpha: 0.6),
                      backgroundColor: Colors.white.withValues(alpha: 0.12),
                    ),
                    Text(
                      '$left',
                      style: _soft(11, alpha: 0.8, weight: FontWeight.w800),
                    ),
                  ],
                ),
              );
        return Semantics(
          button: true,
          enabled: ready && !deleting,
          label: ready
              ? 'Delete my account'
              : 'Delete my account, available in $left seconds',
          excludeSemantics: true,
          child: GestureDetector(
            key: const ValueKey('delete-account-button'),
            onTap: ready && !deleting ? onPressed : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              height: 56,
              decoration: BoxDecoration(
                color: ready
                    ? const Color(0xFFEF4444).withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: ready
                      ? _kDangerOnNight.withValues(alpha: 0.7)
                      : Colors.white.withValues(alpha: 0.16),
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      deleting ? 'Deleting your account…' : 'Delete my account',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (c, a) =>
                        ScaleTransition(scale: a, child: c),
                    child: trailing,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Farewell ───────────────────────────────────────────────────────────────

/// After the deletion: the words rise in under the sky's crescent — the hilal
/// that returns, as in the goodbye email. The only way on is Done.
class _Farewell extends StatelessWidget {
  const _Farewell({
    super.key,
    required this.email,
    required this.animate,
    required this.onDone,
  });

  final String? email;
  final bool animate;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
      child: Column(
        children: [
          const Spacer(flex: 3),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: animate ? 0.0 : 1.0, end: 1.0),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 16 * (1 - t)),
                child: child,
              ),
            ),
            child: Column(
              children: [
                const Text(
                  'ACCOUNT DELETED',
                  style: OnboardingText.eyebrow,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Until we meet '),
                      TextSpan(
                        text: 'again',
                        style: OnboardingText.headline(fontSize: 34).copyWith(
                          fontStyle: FontStyle.italic,
                          color: OnboardingText.goldOnBlue,
                        ),
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: OnboardingText.headline(fontSize: 34),
                ),
                const SizedBox(height: 14),
                Text(
                  email == null
                      ? 'Thank you for the time you spent with us. '
                            'You’re always welcome back.'
                      : 'Thank you for the time you spent with us. We’ve sent a '
                            'goodbye note to $email. You’re always welcome back.',
                  textAlign: TextAlign.center,
                  style: OnboardingText.subtitle,
                ),
              ],
            ),
          ),
          const Spacer(flex: 4),
          OnboardingPrimaryButton(
            label: 'Done',
            icon: Icons.arrow_forward_rounded,
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}
