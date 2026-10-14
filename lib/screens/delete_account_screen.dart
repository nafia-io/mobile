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

part 'delete_account_screen/chrome.dart';
part 'delete_account_screen/before_you_go.dart';
part 'delete_account_screen/why_leaving.dart';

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
