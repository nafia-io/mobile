part of '../transaction_detail_sheet.dart';

// ── Row card ─────────────────────────────────────────────────────────────────

/// One shared grouped-list card — a surfaceAlt container with dividers
/// auto-inserted between rows, so a section reads as one continuous card
/// rather than a stack of individually-bordered rows.
class _RowCard extends StatelessWidget {
  final List<Widget> children;

  const _RowCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: context.nc.border,
              ),
          ],
        ],
      ),
    );
  }
}

/// Shared row shell for the actions card: icon, title (+ optional subtitle),
/// trailing control. Padding is fixed regardless of content so a row never
/// changes size when its state changes (e.g. goal linked vs. not).
class _ActionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback? onTap;
  final bool busy;

  /// Replaces the round icon plate, for a row that has a picture of its own to show (a linked
  /// goal's badge). It is the same 34pt as the plate, so the rows still line up.
  final Widget? leading;

  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.trailing,
    required this.onTap,
    this.busy = false,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: busy ? 0.6 : 1.0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                leading ??
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 16, color: iconColor),
                    ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The trailing "opens something" chevron, shared by every tappable row so
/// they can't drift to different sizes (they had: 18 here, 20 there). One
/// size, one colour. Its box height is close enough to the rows' value-text
/// line box that the outer [_ActionRow] Row's centre alignment lands it on
/// the text's optical centre without a magic pixel nudge.
class _RowChevron extends StatelessWidget {
  const _RowChevron();

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.chevron_right_rounded,
      size: 18,
      color: context.nc.textMuted,
    );
  }
}

/// The compact pill presentation [CategoryRow], [TagsRow], [SadaqahToggleRow]
/// and [TransactionKindRow] switch to when built with `compact: true` — used
/// by the review deck, which sits its editing controls directly on a
/// colour-washed card rather than a boxed white list the way the sheet does.
/// Only the *rendering* differs: every one of those widgets keeps its own
/// state and network calls untouched, so this is never a second
/// implementation of "save a category" or "toggle sadaqah" to drift out of
/// sync with the sheet's — it's the same `State`, a different `build()`
/// branch. `active` means "filled, in `color`" — the toggle rows pass their
/// current on/off value; `Category`/`Tags`, which always show *something*
/// rather than being a switch, always pass `true`.
class _ChipControl extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final bool busy;

  const _ChipControl({
    required this.icon,
    required this.color,
    required this.label,
    required this.active,
    required this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? color : Colors.white;
    return Opacity(
      opacity: busy ? 0.6 : 1,
      // A tap here can change `label` (a picked category, a tag count) to
      // something a different width — the whole point of quick-action chips
      // is that they're tapped in place, repeatedly, without the layout
      // around them jumping. AnimatedSize eases the pill's own size across
      // that change instead of snapping to it, and — since it's a plain
      // relayout, not a transform — every sibling in the same Wrap/Row
      // reflows smoothly alongside it for free.
      child: AnimatedSize(
        duration: kListItemMotion,
        curve: Curves.easeOutCubic,
        alignment: Alignment.center,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(100),
            onTap: busy ? null : onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: active
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(100),
                border: active
                    ? null
                    : Border.all(color: Colors.white.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: fg),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
