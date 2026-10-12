import 'package:flutter/material.dart';

import '../config/theme.dart';

/// Extra clearance above the screen's own top safe-area inset when capping
/// [showInfoSheet]'s height — without it, a sheet tall enough to need
/// the cap would sit flush against the status bar/notch on a device with a
/// small inset, rather than leaving it any breathing room.
const _kSheetTopClearance = 32.0;

/// The app's explanation sheet — what an (i) icon opens: a title, a message
/// and a "Got it" button, in the "popup from below" convention (a bottom
/// sheet) rather than a `Tooltip` bubble, which is easy to dismiss by
/// accident, points at the centre of whatever it wraps rather than at the
/// icon, and cannot be scrolled or take a real button.
///
/// The cap is derived from the screen's own top safe-area inset
/// (`screenHeight - topInset - _kSheetTopClearance`) rather than a flat
/// fraction of the screen: a flat 80% either wasted room on a tall phone
/// (forcing a scroll the content didn't need) or, on a short one, could in
/// principle still reach the status bar — deriving it from the actual inset
/// gives every device the same real clearance and the most height the
/// content could ever need before scrolling kicks in at all. Follows
/// `currency_change_sheet.dart`'s scrollable-sheet shape otherwise (handle
/// bar → header outside the scroll → a scrollable message → a pinned
/// footer button), not a plain `Column` sized to its natural height: the
/// combined estimated+FX explanation can still exceed even this taller cap
/// on a short device at a large text scale — a real `RenderFlex overflowed`
/// in testing, not a hypothetical one.
Future<void> showInfoSheet(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight:
            MediaQuery.sizeOf(sheetCtx).height -
            MediaQuery.paddingOf(sheetCtx).top -
            _kSheetTopClearance,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: sheetCtx.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: sheetCtx.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Flexible(child: _ScrollableSheetMessage(message: message)),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: ElevatedButton(
                onPressed: () => Navigator.pop(sheetCtx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: NafiaColors.brand,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Got it',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// [showInfoSheet]'s scrollable message, with a bottom fade that
/// appears only while there's more text below the fold — the cue that was
/// missing before: a plain `ListView` gives no visible sign that swiping
/// reveals anything further, and cutting the message off mid-sentence at
/// the fold read as broken rather than as "keep scrolling." The fade fades
/// itself back out once the user actually reaches the end, so it never
/// lingers as a permanent hint past the point it's still true.
class _ScrollableSheetMessage extends StatefulWidget {
  final String message;
  const _ScrollableSheetMessage({required this.message});

  @override
  State<_ScrollableSheetMessage> createState() =>
      _ScrollableSheetMessageState();
}

class _ScrollableSheetMessageState extends State<_ScrollableSheetMessage> {
  final _controller = ScrollController();
  bool _hasMoreBelow = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateHasMoreBelow);
    // The controller has no metrics yet during this very first build — the
    // real content height (and so whether it overflows at all) is only
    // known once the ListView has actually laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateHasMoreBelow());
  }

  void _updateHasMoreBelow() {
    if (!_controller.hasClients) return;
    final hasMore =
        _controller.position.maxScrollExtent - _controller.position.pixels > 4;
    if (hasMore != _hasMoreBelow) setState(() => _hasMoreBelow = hasMore);
  }

  @override
  void dispose() {
    _controller.removeListener(_updateHasMoreBelow);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ListView(
          controller: _controller,
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
          children: [
            Text(
              widget.message,
              style: TextStyle(
                fontSize: 14,
                color: context.nc.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: _hasMoreBelow ? 1 : 0,
              child: Container(
                height: 24,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      context.nc.surface,
                      context.nc.surface.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
