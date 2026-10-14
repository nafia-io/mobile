import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../config/theme.dart';

/// Shows a brief message that always renders above whatever is currently on
/// screen — including an already-open modal sheet or dialog — and stacks
/// with any other currently-showing toast rather than replacing it.
///
/// A regular `SnackBar` is tied to whichever `Scaffold`/route showed it and
/// has no always-on-top surface of its own: `ScaffoldMessenger` only ever
/// presents it on the nearest *registered root* `Scaffold` (see the Flutter
/// SDK's own scaffold.dart — nested Scaffolds under the same messenger defer
/// to whichever one has no registered Scaffold ancestor), so calling it from
/// inside an already-open sheet still shows the message on the screen
/// *underneath* that sheet, where it's invisible until the sheet closes.
/// This bypasses `ScaffoldMessenger` entirely and inserts straight into the
/// app's root `Overlay` instead, so it always paints above whatever route is
/// currently on screen at the moment it's shown. Pairs with
/// `SnackBarClearingNavigatorObserver` (`router/`), which dismisses the
/// whole stack when a *later* route opens on top of it.
///
/// Calling this again with the exact same [message] as an already-showing
/// toast doesn't add a second one — it just resets that toast's dismiss
/// timer, on the theory that a repeated identical message means "still
/// true," not "say it twice." That renewal also *revives* a toast that's
/// mid-exit-animation (its timer just expired a moment ago, but it hasn't
/// finished animating out and been removed yet) rather than only matching
/// fully-active ones — without this, a renewal landing in that narrow
/// window would find no match, and start a second, genuinely duplicate
/// toast right as the first was fading away, which is exactly the
/// "overlapping instead of renewing" bug this exists to prevent. A
/// genuinely different message stacks above the others instead of
/// replacing them, so an in-flight message never gets silently cut off by
/// an unrelated one.
void showTopToast(
  BuildContext context, {
  required String message,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  final existing = _toasts.where((t) => t.message == message).firstOrNull;
  if (existing != null) {
    existing.timer?.cancel();
    existing.timer = Timer(duration, () => _dismiss(existing.id));
    if (existing.dismissing) {
      existing.dismissing = false;
      _notify();
    }
    return;
  }

  _ensureOverlay(context);
  final entry = _ToastEntry(
    id: _nextId++,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
  );
  entry.timer = Timer(duration, () => _dismiss(entry.id));
  _toasts.add(entry);
  _notify();
}

/// Dismisses every currently-showing toast (each plays its own exit
/// animation). Safe to call when none are showing.
void dismissTopToast() {
  for (final entry in List.of(_toasts)) {
    _dismiss(entry.id);
  }
}

/// How long a toast takes to fade/grow into view.
const Duration kTopToastEnterDuration = Duration(milliseconds: 260);

/// How long a toast takes to fade/shrink out of view once dismissed — it's
/// actually removed from the stack this long after [_dismiss] is called,
/// once its own exit animation has finished (unless [showTopToast] revives
/// it with the same message before then).
const Duration kTopToastExitDuration = Duration(milliseconds: 220);

// ── Internal stack management ───────────────────────────────────────────────
//
// Module-level: there's only ever one overlay entry / one _ToastStack for the whole app, imperatively
// driven from showTopToast/dismissTopToast rather than owned by any widget's
// State — the whole point is that callers don't need a BuildContext that
// outlives the widget that called them.

int _nextId = 0;
final List<_ToastEntry> _toasts = [];
OverlayEntry? _overlayEntry;
_ToastStackState? _stackState;

class _ToastEntry {
  final int id;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  Timer? timer;
  bool dismissing = false;

  /// Bumped every time [_dismiss] actually starts a new exit cycle for this
  /// entry. Distinguishes "this toast is *still* the one that started
  /// dismissing a moment ago" from "this toast was revived and dismissed
  /// again since" — both look identical as just `dismissing == true`, but
  /// only a removal callback whose captured generation still matches the
  /// current one belongs to the cycle that's actually finishing.
  int dismissGeneration = 0;

  _ToastEntry({
    required this.id,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
}

void _ensureOverlay(BuildContext context) {
  if (_overlayEntry != null) return;
  final overlay = Overlay.of(context, rootOverlay: true);
  _overlayEntry = OverlayEntry(builder: (context) => const _ToastStack());
  overlay.insert(_overlayEntry!);
}

void _removeOverlayIfEmpty() {
  if (_toasts.isNotEmpty) return;
  _overlayEntry?.remove();
  _overlayEntry = null;
}

void _notify() => _stackState?.refresh();

/// Starts (or is a no-op for) one toast's exit animation. The entry stays in
/// [_toasts] — marked [_ToastEntry.dismissing] — for exactly
/// [kTopToastExitDuration] so its own shrink/fade-out animation has time to
/// finish before it's actually removed and its neighbors reflow.
void _dismiss(int id) {
  final entry = _toasts.where((t) => t.id == id).firstOrNull;
  if (entry == null || entry.dismissing) return;
  entry.timer?.cancel();
  entry.dismissing = true;
  final myGeneration = ++entry.dismissGeneration;
  _notify();
  Future.delayed(kTopToastExitDuration, () {
    // If showTopToast revived this entry (same message shown again) while
    // it was mid-exit, it's no longer `dismissing` -- or it went through a
    // whole *second* dismiss cycle since (revived, then dismissed again) --
    // either way this scheduled removal is stale and must not undo that.
    final current = _toasts.where((t) => t.id == id).firstOrNull;
    if (current == null ||
        !current.dismissing ||
        current.dismissGeneration != myGeneration) {
      return;
    }
    _toasts.removeWhere((t) => t.id == id);
    _notify();
    _removeOverlayIfEmpty();
  });
}

// ── Widgets ──────────────────────────────────────────────────────────────────

class _ToastStack extends StatefulWidget {
  const _ToastStack();

  @override
  State<_ToastStack> createState() => _ToastStackState();
}

class _ToastStackState extends State<_ToastStack> {
  @override
  void initState() {
    super.initState();
    _stackState = this;
  }

  @override
  void dispose() {
    if (identical(_stackState, this)) _stackState = null;
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Newest at the end of the list, so it renders as the *last* (bottom-
    // most) child here -- the position closest to where it enters from,
    // pushing earlier toasts up above it rather than appearing on top of
    // them or replacing them.
    // The root Overlay sits above every route's Scaffold, so none of them
    // has consumed the keyboard's `viewInsets` by here. `padding.bottom`
    // already drops to 0 while the keyboard is up (it's the home-indicator
    // inset the keyboard covers), so the larger of the two is whichever one
    // is actually on screen.
    final media = MediaQuery.of(context);
    return Positioned(
      left: 16,
      right: 16,
      bottom: math.max(media.viewInsets.bottom, media.padding.bottom) + 16,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in _toasts)
            _ToastItem(key: ValueKey(entry.id), entry: entry),
        ],
      ),
    );
  }
}

/// One toast's own enter/exit animation — rises, fades, and grows into view
/// on mount; reverses (sinks, fades, shrinks back out) once
/// [_ToastEntry.dismissing] flips true, and reverses *back* if it flips false
/// again before the reverse finished (a same-message renewal arriving while
/// this toast was mid-exit — see [showTopToast]'s renewal doc). All three
/// motions share one [_controller] so they stay in lockstep, but are combined
/// in a specific order — see [build]:
///
/// - [_controller]'s own raw value drives the [SizeTransition] — what makes
///   the stack *reflow*. It's the space this toast actually occupies, so a
///   toast still above this one visibly glides into the gap as this one
///   shrinks, rather than snapping when it's removed.
/// - [_rise] drives a [Transform.translate] wrapped *around* that
///   [SizeTransition], not a [SlideTransition] nested inside it. The first
///   attempt at this nested the slide inside the SizeTransition's clip, and
///   the motion was barely visible — the clip window itself is small early
///   in the animation, so a translate happening inside it just moves content
///   in and out of a space too small to show it. Translating the box the
///   SizeTransition has already produced keeps the rise visible the whole
///   time regardless of the current clip size.
/// - [_fade] is the opacity, innermost of the three.
///
/// A dismissed toast stays mounted (still animating) for
/// [kTopToastExitDuration] after [_dismiss] before [_ToastOverlay] actually
/// removes it — removing it any earlier would cut the exit motion short and
/// cause the exact snap this exists to avoid.
class _ToastItem extends StatefulWidget {
  final _ToastEntry entry;

  const _ToastItem({super.key, required this.entry});

  @override
  State<_ToastItem> createState() => _ToastItemState();
}

class _ToastItemState extends State<_ToastItem>
    with SingleTickerProviderStateMixin {
  /// How far the toast rises on enter (and sinks back on exit), in logical
  /// pixels. A *fixed pixel* offset applied via [Transform.translate] outside
  /// the [SizeTransition] in [build] — not a [SlideTransition] nested inside
  /// it, which was tried first and didn't work: [SizeTransition] clips its
  /// child to a growing/shrinking window, so a translate happening *inside*
  /// that clip mostly just moved content in and out of a window too small to
  /// show it yet, reading as barely-there. Applying the rise to the box the
  /// SizeTransition has already produced — however tall it currently is —
  /// keeps the motion visible for the animation's whole length.
  static const double _riseDistance = 14;

  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _rise;

  /// This widget's own last-seen copy of [_ToastEntry.dismissing] — deliberately
  /// *not* compared against `oldWidget.entry.dismissing` in [didUpdateWidget].
  /// [_ToastEntry] is a mutable object shared by reference: [_dismiss] flips
  /// `dismissing` on the entry itself and *then* triggers the rebuild, so by the
  /// time `didUpdateWidget` runs, `oldWidget.entry` and `widget.entry` are the
  /// same object — `oldWidget.entry.dismissing` already reads the *new* value
  /// too, and a transition check against it can never fire. [_wasDismissing] is
  /// this state's own snapshot, taken *before* the mutation is observed here, so
  /// it actually captures what changed.
  bool _wasDismissing = false;

  @override
  void initState() {
    super.initState();
    _wasDismissing = widget.entry.dismissing;
    _controller = AnimationController(
      vsync: this,
      duration: kTopToastEnterDuration,
      reverseDuration: kTopToastExitDuration,
    );
    _fade = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _rise = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _ToastItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isDismissing = widget.entry.dismissing;
    if (isDismissing && !_wasDismissing) {
      _controller.reverse();
    } else if (!isDismissing && _wasDismissing) {
      _controller.forward();
    }
    _wasDismissing = isDismissing;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: AnimatedBuilder(
        animation: _rise,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, (1 - _rise.value) * _riseDistance),
          child: child,
        ),
        child: SizeTransition(
          sizeFactor: _controller,
          axisAlignment: -1,
          child: FadeTransition(
            opacity: _fade,
            child: _ToastCard(entry: widget.entry),
          ),
        ),
      ),
    );
  }
}

class _ToastCard extends StatelessWidget {
  final _ToastEntry entry;

  const _ToastCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    // Background/shape mirror NafiaTheme's own SnackBarThemeData, so this
    // reads as "the same notification" as every default SnackBar in the app
    // (brand-blue, not a stock Material chip) rather than a visually
    // distinct second notification style.
    final snackTheme = Theme.of(context).snackBarTheme;
    final background =
        snackTheme.backgroundColor ??
        Theme.of(context).colorScheme.inverseSurface;
    final textStyle =
        snackTheme.contentTextStyle ?? const TextStyle(color: Colors.white);
    final radius =
        (snackTheme.shape as RoundedRectangleBorder?)?.borderRadius ??
        BorderRadius.circular(14);
    // Gold rather than a dimmed neutral -- the app's second brand accent
    // (round-ups, sadaqah, "spent toward" amounts), so the one interactive
    // control on a toast reads as Nafia's, not a generic close glyph.
    const accentColor = NafiaColors.gold;

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
        decoration: BoxDecoration(
          color: background,
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                entry.message,
                style: textStyle.copyWith(fontSize: 13.5),
              ),
            ),
            if (entry.actionLabel != null) ...[
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () {
                  entry.onAction?.call();
                  _dismiss(entry.id);
                },
                child: Text(
                  entry.actionLabel!,
                  style: textStyle.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 2),
            // Compact by design, not the usual 48dp minimum -- a toast
            // already dismisses itself, so this is a convenience for
            // cutting that short, not the primary way to act on it.
            IconButton(
              onPressed: () => _dismiss(entry.id),
              icon: Icon(
                Icons.close_rounded,
                size: 14,
                color: accentColor.withValues(alpha: 0.85),
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              visualDensity: VisualDensity.compact,
              splashRadius: 16,
            ),
          ],
        ),
      ),
    );
  }
}
