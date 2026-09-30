import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/theme.dart';
import 'top_toast.dart';

/// One line of text with a copy-to-clipboard affordance that does **not**
/// pull the text off-center.
///
/// The naive version of this row is `Row(mainAxisSize: min, [Flexible(text),
/// gap, icon])`: the icon's width shifts the whole row's own center away
/// from whatever it's meant to sit centered under (an avatar above it, a
/// hero column) — so the *text*, the thing actually being read, looks
/// off-balance even though the row technically centers itself.
///
/// The fix is **not** a spacer sized to a guessed constant — [CopyIconButton]
/// looks like a fixed 32×32 from its own `BoxConstraints`, but Material's
/// `IconButton` folds in its own padding/tap-target rules on top of that, so
/// its real rendered width is something else again (and could change with a
/// theme or a Flutter upgrade). Mirroring a *widget*, not a *number*, is what
/// the notification deck's own invisible sizer already does for the same
/// reason (see mobile/CLAUDE.md) — an invisible, non-interactive clone of the
/// exact same button on the opposite side guarantees identical width by
/// construction, for whatever that width actually turns out to be, forever.
class CopyableLine extends StatelessWidget {
  final String text;
  final String copyValue;
  final TextStyle style;
  final int maxLines;
  final TextAlign textAlign;

  const CopyableLine({
    super.key,
    required this.text,
    required this.copyValue,
    required this.style,
    this.maxLines = 1,
    this.textAlign = TextAlign.center,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        IgnorePointer(
          child: ExcludeSemantics(
            child: Opacity(
              opacity: 0,
              // A distinct key from the real button below — both are the
              // same widget type, and a test (or anything else walking the
              // tree by type) needs to tell the measuring ghost apart from
              // the one that's actually interactive.
              child: CopyIconButton(
                key: const ValueKey('copyable_line_ghost'),
                value: copyValue,
              ),
            ),
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: style,
            textAlign: textAlign,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        CopyIconButton(
          key: const ValueKey('copyable_line_button'),
          value: copyValue,
        ),
      ],
    );
  }
}

/// A compact copy-to-clipboard affordance. [CopyableLine] mirrors an
/// invisible clone of this exact widget on the opposite side of its row to
/// stay centered, whatever this one's real rendered size turns out to be —
/// see [CopyableLine]'s own doc comment for why that's a clone and not a
/// hardcoded number.
class CopyIconButton extends StatelessWidget {
  final String value;
  const CopyIconButton({super.key, required this.value});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(Icons.copy_rounded, size: 14, color: context.nc.textMuted),
      tooltip: 'Copy',
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onPressed: () {
        Clipboard.setData(ClipboardData(text: value));
        HapticFeedback.selectionClick();
        showTopToast(context, message: 'Copied');
      },
    );
  }
}
