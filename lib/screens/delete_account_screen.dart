import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/account_deletion.dart';
import '../providers/account_deletion_provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/onboarding/onboarding_backdrop.dart';
import '../widgets/onboarding/onboarding_primary_button.dart';
import '../widgets/onboarding/onboarding_text_styles.dart';
import '../widgets/top_toast.dart';

/// Deleting an account: a full-screen flow on the onboarding sky (the app's
/// full-screen pages — tour, paywall, connect — share it), in two pages and a
/// farewell. The sky's own crescent is the only moon: the hilal that always
/// returns, as the goodbye email says.
///
/// 1. **Before you go** — what deleting means, in plain words (no counts: they
///    cost queries and add nothing), and a subscription that would go on
///    billing. Keeping the account is the white button; "Continue" is quiet.
/// 2. **Why are you leaving?** — the reasons get a page of their own, which is
///    what makes people answer, and two answer back on the spot (taking a break
///    → sign out instead; privacy → read-only). "Delete my account" sits under
///    them, locked behind a [countdown] that starts when the page appears — the
///    seconds they spend reading the reasons.
/// 3. **Farewell** — the session is ended locally first
///    ([AuthNotifier.endDeletedSession]), then "Until we meet again"; Done
///    goes to sign-in.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({
    super.key,
    this.countdown = const Duration(seconds: 5),
    this.animate = true,
  });

  /// How long "Delete my account" stays locked once the reasons page appears.
  final Duration countdown;

  /// The farewell's entrance. Off in tests.
  final bool animate;

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

enum _Page { beforeYouGo, why }

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _countdown = AnimationController(
    vsync: this,
    duration: widget.countdown,
  );
  final _comment = TextEditingController();
  final Set<DeletionReason> _reasons = {};

  _Page _page = _Page.beforeYouGo;
  DeletionPreview? _preview;
  bool _deleting = false;
  bool _deleted = false;
  String? _email;

  @override
  void initState() {
    super.initState();
    _countdown.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        unawaited(HapticFeedback.selectionClick());
      }
    });
    _loadPreview();
  }

  @override
  void dispose() {
    _countdown.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _loadPreview() async {
    try {
      final p = await ref.read(accountDeletionApiProvider).preview();
      if (mounted) setState(() => _preview = p);
    } catch (_) {
      // Without it the flow still works; it just can't name a subscription.
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/settings');
    }
  }

  void _toWhy() {
    HapticFeedback.selectionClick();
    setState(() => _page = _Page.why);
    // The countdown runs while they read the reasons; going back and forth
    // does not start it over.
    if (!_countdown.isAnimating && !_countdown.isCompleted) {
      _countdown.forward();
    }
  }

  void _back() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _page = _Page.beforeYouGo);
  }

  void _toggle(DeletionReason r) {
    HapticFeedback.selectionClick();
    setState(() => _reasons.contains(r) ? _reasons.remove(r) : _reasons.add(r));
  }

  Future<void> _signOutInstead() async {
    await ref.read(authProvider.notifier).logout();
    if (mounted) context.go('/login');
  }

  Future<void> _delete() async {
    if (_deleting || !_countdown.isCompleted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _deleting = true);
    // Read before the session ends: the farewell names where the goodbye went.
    _email = (await ref.read(authProvider.future)).email;
    try {
      await ref
          .read(accountDeletionApiProvider)
          .delete(
            reasons: _reasons,
            comment: _reasons.isEmpty ? null : _comment.text,
          );
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      showTopToast(
        context,
        message: "Couldn't delete your account. Please try again.",
      );
      return;
    }
    await ref.read(authProvider.notifier).endDeletedSession();
    if (!mounted) return;
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _deleting = false;
      _deleted = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: _page == _Page.beforeYouGo && !_deleting && !_deleted,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _page == _Page.why && !_deleting && !_deleted) {
            _back();
          }
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF0A1128),
          body: OnboardingBackdrop(
            // The night sky, not the bright blue: every line here is meant to
            // be read, and small white copy only clears 4.5:1 on the night.
            night: true,
            child: SafeArea(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 600),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeIn,
                child: _deleted
                    ? _Farewell(
                        key: const ValueKey('farewell'),
                        email: _email,
                        animate: widget.animate,
                        onDone: () => context.go('/login'),
                      )
                    : Column(
                        key: const ValueKey('flow'),
                        children: [
                          _TopBar(
                            page: _page,
                            onClose: _deleting ? null : _close,
                            onBack: _deleting ? null : _back,
                          ),
                          Expanded(
                            child: _PageSwitcher(
                              child: _page == _Page.beforeYouGo
                                  ? _BeforeYouGo(
                                      key: const ValueKey(_Page.beforeYouGo),
                                      subscription: _preview?.subscription,
                                      animate: widget.animate,
                                      onKeep: _close,
                                      onContinue: _toWhy,
                                    )
                                  : _WhyLeaving(
                                      key: const ValueKey(_Page.why),
                                      selected: _reasons,
                                      onToggle: _deleting ? null : _toggle,
                                      comment: _comment,
                                      onSignOutInstead: _signOutInstead,
                                      countdown: _countdown,
                                      seconds: widget.countdown.inSeconds,
                                      deleting: _deleting,
                                      onDelete: _delete,
                                      onKeep: _deleting ? null : _close,
                                    ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Chrome ─────────────────────────────────────────────────────────────────

/// Close on the first page, back on the second, and where they are in two.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.page,
    required this.onClose,
    required this.onBack,
  });

  final _Page page;
  final VoidCallback? onClose;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final first = page == _Page.beforeYouGo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          // A solid disc with a rim, not a faint wash: the sky art puts stars
          // (and the crescent's glow) under this corner, and a 12%-white circle
          // let one swallow the ✕.
          IconButton(
            tooltip: first ? 'Close' : 'Back',
            onPressed: first ? onClose : onBack,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF0A1128).withValues(alpha: 0.82),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
              minimumSize: const Size(44, 44),
            ),
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                first ? Icons.close_rounded : Icons.arrow_back_rounded,
                key: ValueKey(first),
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
          const Spacer(),
          Semantics(
            label: 'Step ${first ? 1 : 2} of 2',
            child: Row(
              children: [
                for (final p in _Page.values) ...[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    width: p == page ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: p == page
                          ? OnboardingText.goldOnBlue
                          : Colors.white.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  if (p != _Page.values.last) const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const Spacer(),
          const SizedBox(width: 44),
        ],
      ),
    );
  }
}

/// The two pages move like pages: the reasons come in from the right as
/// "before you go" leaves to the left, and back reverses it.
class _PageSwitcher extends StatelessWidget {
  const _PageSwitcher({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) =>
          Stack(children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final fromRight = child.key == const ValueKey(_Page.why);
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: const Interval(0.2, 1),
          ),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(fromRight ? 0.25 : -0.25, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// White-on-night body copy, for the lines the onboarding styles don't cover.
TextStyle _soft(double size, {double alpha = 0.82, FontWeight? weight}) =>
    TextStyle(
      fontSize: size,
      height: 1.4,
      fontWeight: weight ?? FontWeight.w400,
      color: Colors.white.withValues(alpha: alpha),
    );

/// A frosted panel on the night — the flow's card.
BoxDecoration _glass({Color? tint, double radius = 20}) => BoxDecoration(
  color: (tint ?? Colors.white).withValues(alpha: tint == null ? 0.08 : 0.14),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(
    color: (tint ?? Colors.white).withValues(alpha: tint == null ? 0.18 : 0.45),
  ),
);

/// A scroll area fades out above the actions instead of ending on a hard edge.
const _fadeAtBottom = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  stops: [0, 0.9, 1],
  colors: [Colors.white, Colors.white, Colors.transparent],
);

/// Soft red that holds on the night (the theme's negative is for cream).
const _kDangerOnNight = Color(0xFFFCA5A5);

// ── Page 1 · Before you go ─────────────────────────────────────────────────

class _BeforeYouGo extends StatelessWidget {
  const _BeforeYouGo({
    super.key,
    required this.subscription,
    required this.animate,
    required this.onKeep,
    required this.onContinue,
  });

  final DeletionSubscription? subscription;
  final bool animate;
  final VoidCallback onKeep;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => _fadeAtBottom.createShader(rect),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: Column(
                children: [
                  const SizedBox(height: 36),
                  const Text(
                    'BEFORE YOU GO',
                    style: OnboardingText.eyebrow,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'We’d be sorry\nto see you go.',
                    textAlign: TextAlign.center,
                    style: OnboardingText.headline(fontSize: 32),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Deleting your account is permanent. Here’s what that means.',
                    textAlign: TextAlign.center,
                    style: OnboardingText.subtitle,
                  ),
                  const SizedBox(height: 26),
                  Container(
                    decoration: _glass(),
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: const Column(
                      children: [
                        _Consequence(
                          icon: Icons.account_balance_outlined,
                          title: 'Your banks are disconnected',
                          body: 'Nafia’s read-only access ends right away.',
                        ),
                        _Consequence(
                          icon: Icons.receipt_long_outlined,
                          title: 'Your history is erased',
                          body: 'Transactions, categories, tags and insights.',
                        ),
                        _Consequence(
                          icon: Icons.flag_outlined,
                          title: 'Your plans are erased',
                          body: 'Goals, budgets, round-ups and settings.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.history_toggle_off,
                        size: 17,
                        color: _kDangerOnNight,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          'This can’t be undone.',
                          style: _soft(
                            13.5,
                            alpha: 1,
                            weight: FontWeight.w700,
                          ).copyWith(color: _kDangerOnNight),
                        ),
                      ),
                    ],
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: subscription == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: _SubscriptionNote(
                              subscription: subscription!,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: Column(
            children: [
              OnboardingPrimaryButton(
                label: 'Keep my account',
                icon: Icons.check_rounded,
                onPressed: onKeep,
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: onContinue,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white.withValues(alpha: 0.85),
                  minimumSize: const Size(double.infinity, 48),
                ),
                child: const Text(
                  'Continue to delete',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Consequence extends StatelessWidget {
  const _Consequence({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: OnboardingText.goldOnBlue.withValues(alpha: 0.14),
            ),
            child: Icon(icon, size: 19, color: OnboardingText.goldOnBlue),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: _soft(15, alpha: 1, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(body, style: _soft(13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A store subscription keeps billing after the account is gone — only the
/// store can cancel it, so the note says exactly where. A Nafia-billed one
/// ends with the account, and the note says that too.
class _SubscriptionNote extends StatelessWidget {
  const _SubscriptionNote({required this.subscription});

  final DeletionSubscription subscription;

  @override
  Widget build(BuildContext context) {
    final store = subscription.continuesAfterDeletion;
    final storeName = switch (subscription.billing) {
      DeletionBilling.appStore => 'the App Store',
      DeletionBilling.googlePlay => 'Google Play',
      DeletionBilling.nafia => 'Nafia',
    };
    final where = subscription.billing == DeletionBilling.googlePlay
        ? 'the Play Store → your profile → Payments & subscriptions'
        : 'Settings → your name → Subscriptions';
    const amber = Color(0xFFFBBF24);
    const green = Color(0xFF6EE7B7);
    return Container(
      decoration: _glass(tint: store ? amber : green, radius: 16),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            store ? Icons.warning_amber_rounded : Icons.check_circle_outline,
            size: 20,
            color: store ? amber : green,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  store
                      ? 'Your subscription won’t stop on its own'
                      : 'Your subscription ends with your account',
                  style: _soft(14.5, alpha: 1, weight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  store
                      ? 'It’s billed by $storeName, and deleting your account '
                            'doesn’t cancel it. To stop being charged, cancel '
                            'it in $where.'
                      : 'You won’t be charged again.',
                  style: _soft(13.5, alpha: 0.8),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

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
