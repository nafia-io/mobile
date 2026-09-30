import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/theme.dart';
import '../../models/report_breakdown.dart';
import '../../utils/category_color.dart';
import '../skeleton_text.dart';
import 'report_breakdown_chart.dart' show reportBucketColor;

/// The pie's legend: one line of small colour-dot + name chips, in the pie's own order,
/// scrolling sideways when there are more than fit.
///
/// Where it sits and how much room it takes is the whole design. Directly under the chart,
/// because that is where the eye goes to ask "which colour is which"; one line tall, however
/// many slices there are (a wrapped legend of thirteen categories would double the height of
/// the chart it explains); and quiet — 12px text, a muted chip, no amounts or percentages
/// (the callout and the Summary carry the figures). The edges fade so the strip reads as
/// scrollable rather than cut off.
///
/// The chips are controls, not just a key. A thin slice is hard to hit on the pie itself, so
/// the chip is the reliable way to pick it; tapping the selected chip again clears the
/// selection. The selected chip is scrolled into view, so a slice picked on the pie is never
/// left highlighted somewhere off-screen in the strip.
///
/// **Search appears only when there is something to search through.** A strip that fits on
/// the screen needs no finding aid, so the search button is absent until the chips actually
/// overflow (judged from the scroll extent of the unfiltered strip, so filtering — which
/// shrinks the chips — can never make the button vanish under the user's thumb). It is pinned
/// at the leading edge, outside the scroll, so it is always where the eye left it. Tapped, it
/// widens in place into a field and the chips beside it filter as you type, still in the pie's
/// order; the field's × closes it and restores the strip. It does not open a sheet or take over
/// the row: the strip stays one line and stays the same height, so nothing beneath it moves.
class ReportLegend extends StatefulWidget {
  const ReportLegend({
    super.key,
    required this.buckets,
    required this.selectedId,
    required this.onSelectionChanged,
    this.searchLabel = 'Search',
  });

  final List<ReportBucket> buckets;
  final String? selectedId;

  /// Null clears — reported when the selected chip is tapped again.
  final ValueChanged<String?> onSelectionChanged;

  /// What the search button is called to a screen reader ("Search categories").
  final String searchLabel;

  /// The strip's height: a 30px chip with room around it, so the touch target is generous
  /// even though the chip itself is small.
  static const height = 44.0;

  @override
  State<ReportLegend> createState() => _ReportLegendState();
}

class _ReportLegendState extends State<ReportLegend> {
  static const _pill = 30.0;
  static const _gutter = 16.0;
  static const _motion = Duration(milliseconds: 240);
  static const _curve = Curves.easeOutCubic;
  static const _maxQueryLength = 40;

  // One key per chip, to find the selected one when scrolling it into view. Keyed by id *and
  // occurrence* (see [_chipKey]): a breakdown's ids are not guaranteed unique, and a GlobalKey
  // given to two chips throws.
  final _keys = <String, GlobalKey>{};
  final _scroll = ScrollController();
  final _controller = TextEditingController();
  final _focus = FocusNode();

  bool _open = false;

  // What the search slot was last built to show, to notice the frame it starts to move.
  bool _lastShowSearch = false;
  bool _lastOpen = false;

  /// True while the search slot is animating open, shut, in or out. The strip's viewport
  /// changes width under it, so a scroll aimed at a chip then would land in the wrong place —
  /// [_scrollTo] waits for [_onSlotSettled] instead.
  bool _slotMoving = false;
  String? _pendingReveal;

  /// The trimmed, lower-cased text the chips are filtered by. Empty means "everything".
  String _query = '';

  /// Whether the unfiltered strip has more chips than fit. Only updated while search is
  /// closed, when the chips are unfiltered — see [_onMetrics].
  bool _overflows = false;

  /// The [_keys] entry for the [occurrence]th chip showing [id]. The server folds everything past
  /// its limit into a bucket with `id: "other"`, and the resolver's own fallback category has that
  /// id too, so a breakdown can carry two.
  static String _chipKey(String id, [int occurrence = 0]) => '$id#$occurrence';

  GlobalKey _keyFor(String chipKey) =>
      _keys.putIfAbsent(chipKey, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<ReportBucket> get _visible => _query.isEmpty
      ? widget.buckets
      : [
          for (final b in widget.buckets)
            if (b.name.toLowerCase().contains(_query)) b,
        ];

  void _onFocusChanged() {
    if (!mounted) return;
    // Leaving the field with nothing typed collapses it back to the button; with something
    // typed the filter stays, so the strip keeps showing what was asked for.
    if (!_focus.hasFocus && _open && _query.isEmpty) {
      setState(() => _open = false);
    } else {
      setState(() {}); // the focus ring
    }
  }

  void _openSearch() => setState(() => _open = true);

  void _closeSearch() {
    _focus.unfocus();
    _controller.clear();
    setState(() {
      _open = false;
      _query = '';
    });
  }

  void _onQueryChanged(String text) {
    // The filtered strip is a different strip; start it from the beginning rather than
    // wherever the old one happened to be scrolled to.
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _query = text.trim().toLowerCase());
  }

  bool _onMetrics(ScrollMetricsNotification n) {
    if (_open || n.depth != 0 || n.metrics.axis != Axis.horizontal)
      return false;
    final overflows = n.metrics.maxScrollExtent > 0.5;
    if (overflows != _overflows) setState(() => _overflows = overflows);
    return false;
  }

  @override
  void didUpdateWidget(ReportLegend old) {
    super.didUpdateWidget(old);

    // A different set of slices (another month, or Category ↔ Merchant) is a different
    // legend: a query typed against the old names would filter the new ones to nothing.
    if (!_sameIds(old.buckets, widget.buckets) &&
        (_open || _query.isNotEmpty)) {
      _open = false;
      _query = '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focus.unfocus();
        _controller.clear();
      });
    }

    final id = widget.selectedId;
    if (id != null && id != old.selectedId) _reveal(id);
  }

  static bool _sameIds(List<ReportBucket> a, List<ReportBucket> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  /// Brings a slice picked elsewhere (the pie) into view — closing the search first if it is
  /// filtering that chip out, since a selected slice hidden from the strip is exactly the
  /// "highlighted somewhere off-screen" state this exists to prevent.
  void _reveal(String id) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final hidden =
          _query.isNotEmpty &&
          widget.buckets.any(
            (b) => b.id == id && !b.name.toLowerCase().contains(_query),
          );
      if (hidden) {
        _closeSearch();
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(id));
      } else {
        _scrollTo(id);
      }
    });
  }

  void _scrollTo(String id) {
    if (_slotMoving) {
      _pendingReveal = id;
      return;
    }
    // The first chip showing this id, if the id is shared.
    final ctx = _keys[_chipKey(id)]?.currentContext;
    if (!mounted || ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _onSlotSettled() {
    _slotMoving = false;
    final id = _pendingReveal;
    _pendingReveal = null;
    if (id == null) return;
    // The final widths are applied by this frame's build, which has not run yet.
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(id));
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final showSearch = _open || _overflows;
    if (showSearch != _lastShowSearch || _open != _lastOpen) _slotMoving = true;
    _lastShowSearch = showSearch;
    _lastOpen = _open;

    return SizedBox(
      height: ReportLegend.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fieldWidth = (constraints.maxWidth * 0.44)
              .clamp(140.0, 184.0)
              .toDouble();
          // `lead` is how present the search slot is (0 = absent, 1 = there); `pillWidth` is
          // how wide the pill inside it is (a 30px button, or the field). Two implicit
          // animations on one curve, so the strip beside them glides rather than jumps when
          // the button arrives or the field opens.
          return TweenAnimationBuilder<double>(
            tween: Tween<double>(end: showSearch ? 1 : 0),
            duration: _motion,
            curve: _curve,
            onEnd: _onSlotSettled,
            builder: (context, lead, _) => TweenAnimationBuilder<double>(
              tween: Tween<double>(end: _open ? fieldWidth : _pill),
              duration: _motion,
              curve: _curve,
              onEnd: _onSlotSettled,
              builder: (context, pillWidth, _) => Row(
                children: [
                  if (lead > 0)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _open ? null : _openSearch,
                      child: SizedBox(
                        width: lead * (_gutter + pillWidth),
                        height: ReportLegend.height,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.centerLeft,
                            minWidth: 0,
                            maxWidth: double.infinity,
                            child: Opacity(
                              opacity: lead,
                              child: Padding(
                                padding: const EdgeInsets.only(left: _gutter),
                                child: _LegendSearch(
                                  width: pillWidth,
                                  fullWidth: fieldWidth,
                                  open: _open,
                                  focused: _focus.hasFocus,
                                  controller: _controller,
                                  focusNode: _focus,
                                  label: widget.searchLabel,
                                  onClose: _closeSearch,
                                  onChanged: _onQueryChanged,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // 16 at the screen edge while there is no button; once there is, the strip
                  // starts one chip-gap (8) from the button, so it is spaced like any two chips.
                  Expanded(
                    child: _strip(context, visible, leadingPad: 16 - 8 * lead),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _strip(
    BuildContext context,
    List<ReportBucket> visible, {
    required double leadingPad,
  }) {
    if (visible.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(left: leadingPad, right: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            liveRegion: true,
            child: Text(
              'Nothing matches "${_controller.text.trim()}"',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.nc.textMuted,
              ),
            ),
          ),
        ),
      );
    }
    final seen = <String, int>{};
    final chipKeys = [
      for (final b in visible)
        _keyFor(
          _chipKey(b.id, seen.update(b.id, (n) => n + 1, ifAbsent: () => 0)),
        ),
    ];
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetrics,
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => LinearGradient(
          colors: const [
            Colors.transparent,
            Colors.black,
            Colors.black,
            Colors.transparent,
          ],
          // The padding is as wide as the fade, so the first chip starts exactly where it ends.
          stops: [0, leadingPad / rect.width, 1 - 16 / rect.width, 1],
        ).createShader(rect),
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.only(left: leadingPad, right: 16),
          child: Row(
            children: [
              for (final (i, bucket) in visible.indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _LegendChip(
                    key: chipKeys[i],
                    name: bucket.name,
                    color: reportBucketColor(bucket),
                    selected: bucket.id == widget.selectedId,
                    onTap: () {
                      // Picking a slice ends the search: put the keyboard away so the pie and
                      // the Summary it just changed are what is on screen.
                      _focus.unfocus();
                      widget.onSelectionChanged(
                        bucket.id == widget.selectedId ? null : bucket.id,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pill at the strip's leading edge: a 30px search button that widens into a text field.
///
/// Drawn at [fullWidth] all the time and revealed by clipping to [width], so the field wipes
/// open rather than squeezing its text through every intermediate width.
class _LegendSearch extends StatelessWidget {
  const _LegendSearch({
    required this.width,
    required this.fullWidth,
    required this.open,
    required this.focused,
    required this.controller,
    required this.focusNode,
    required this.label,
    required this.onClose,
    required this.onChanged,
  });

  final double width;
  final double fullWidth;
  final bool open;
  final bool focused;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final VoidCallback onClose;
  final ValueChanged<String> onChanged;

  static const _closeWidth = 40.0;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final openness = ((width - 30) / (fullWidth - 30))
        .clamp(0.0, 1.0)
        .toDouble();

    final pill = Container(
      width: width,
      height: 30,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: nc.muted,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: open && focused
              ? nc.brandAccent.withValues(alpha: 0.55)
              : Colors.transparent,
        ),
      ),
      child: OverflowBox(
        alignment: Alignment.centerLeft,
        minWidth: fullWidth,
        maxWidth: fullWidth,
        child: Row(
          children: [
            const SizedBox(width: 6),
            Icon(
              Icons.search_rounded,
              size: 16,
              color: open ? nc.textPrimary : nc.textSecondary,
            ),
            const SizedBox(width: 6),
            if (open) ...[
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.search,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(
                      _ReportLegendState._maxQueryLength,
                    ),
                  ],
                  onChanged: onChanged,
                  onSubmitted: (_) => focusNode.unfocus(),
                  cursorColor: nc.brandAccent,
                  // The legend sits mid-page, so by default it would open behind the keyboard;
                  // ask for room beneath the field for the chips and the start of the Summary.
                  scrollPadding: const EdgeInsets.only(bottom: 160),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: nc.textPrimary,
                  ),
                  // The pill is the field's chrome (fill, focus ring), so the field itself draws
                  // none. Every border is named because `NafiaTheme`'s input theme sets a
                  // `focusedBorder` and a fill, and `InputDecoration.collapsed` only clears
                  // `border` — a focused field would otherwise draw a second ring inside ours.
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    hintText: 'Search',
                    hintStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: nc.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: _closeWidth),
            ],
          ],
        ),
      ),
    );

    return SizedBox(
      width: width,
      height: ReportLegend.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Center(
              child: open
                  ? pill
                  : Semantics(
                      button: true,
                      label: label,
                      excludeSemantics: true,
                      child: pill,
                    ),
            ),
          ),
          if (open)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: _closeWidth,
              child: Opacity(
                opacity: openness,
                child: Semantics(
                  button: true,
                  label: 'Close search',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onClose,
                    child: Center(
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: nc.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({
    super.key,
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // The hit area is the full strip height; only the 30px chip is drawn.
        child: SizedBox(
          height: ReportLegend.height,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: selected
                    ? tintFor(color, isDark: isDark)
                    : context.nc.muted,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected
                      ? color.withValues(alpha: 0.55)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: selected
                            ? context.nc.textPrimary
                            : context.nc.textSecondary,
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

/// A placeholder with the legend's exact height, so the row beneath the chart is the same
/// size loading and loaded and the Summary below it doesn't move when the legend arrives.
class ReportLegendSkeleton extends StatelessWidget {
  const ReportLegendSkeleton({super.key});

  static const _widths = [84.0, 96.0, 72.0, 90.0, 80.0];

  @override
  Widget build(BuildContext context) {
    // The real strip runs off the edge and scrolls; this one runs off the edge and clips,
    // rather than overflowing on a phone narrower than the pills' total.
    return SizedBox(
      height: ReportLegend.height,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final w in _widths)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: w,
                  height: 30,
                  child: const SkeletonPulse(borderRadius: 15),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
