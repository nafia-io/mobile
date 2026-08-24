import 'dart:async';
import 'package:flutter/material.dart';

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
// Module-level, matching the single-toast version this replaced: there's
// only ever one overlay entry / one _ToastStack for the whole app, imperatively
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
    return Positioned(
      left: 16,
      right: 16,
      bottom: MediaQuery.paddingOf(context).bottom + 16,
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

/// One toast's own enter/exit animation — grows and fades in on mount;
/// reverses (shrinks, fades out) once [_ToastEntry.dismissing] flips true,
/// and reverses *back* (grows, fades back in) if it flips false again
/// before the reverse finished (a same-message renewal arriving while this
/// toast was mid-exit). Removing it from the stack a moment after it
/// finishes dismissing causes no visible jump, and any toast still above it
/// reflows smoothly as this one shrinks rather than snapping into place.
class _ToastItem extends StatefulWidget {
  final _ToastEntry entry;

  const _ToastItem({super.key, required this.entry});

  @override
  State<_ToastItem> createState() => _ToastItemState();
}

class _ToastItemState extends State<_ToastItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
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
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _ToastItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.entry.dismissing && !oldWidget.entry.dismissing) {
      _controller.reverse();
    } else if (!widget.entry.dismissing && oldWidget.entry.dismissing) {
      _controller.forward();
    }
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
      child: SizeTransition(
        sizeFactor: _controller,
        axisAlignment: -1,
        child: FadeTransition(
          opacity: _fade,
          child: _ToastCard(entry: widget.entry),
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
    // Mirrors NafiaTheme's own SnackBarThemeData exactly, so this reads as
    // "the same notification" as every default SnackBar in the app rather
    // than a visually distinct second notification style.
    final snackTheme = Theme.of(context).snackBarTheme;
    final background =
        snackTheme.backgroundColor ??
        Theme.of(context).colorScheme.inverseSurface;
    final textStyle =
        snackTheme.contentTextStyle ?? const TextStyle(color: Colors.white);
    final radius =
        (snackTheme.shape as RoundedRectangleBorder?)?.borderRadius ??
        BorderRadius.circular(12);
    final closeColor = (textStyle.color ?? Colors.white).withValues(alpha: 0.7);

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(child: Text(entry.message, style: textStyle)),
            if (entry.actionLabel != null) ...[
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () {
                  entry.onAction?.call();
                  _dismiss(entry.id);
                },
                child: Text(
                  entry.actionLabel!,
                  style: textStyle.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
            const SizedBox(width: 4),
            // Compact by design, not the usual 48dp minimum -- a toast
            // already dismisses itself, so this is a convenience for
            // cutting that short, not the primary way to act on it.
            IconButton(
              onPressed: () => _dismiss(entry.id),
              icon: Icon(Icons.close_rounded, size: 16, color: closeColor),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              visualDensity: VisualDensity.compact,
              splashRadius: 16,
            ),
          ],
        ),
      ),
    );
  }
}
