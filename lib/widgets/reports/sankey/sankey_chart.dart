import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../models/report_breakdown.dart';
import '../../../models/report_flow.dart';
import '../../../models/report_query.dart';
import '../../../providers/reports_provider.dart';
import '../../../utils/currency_format.dart';
import '../../../utils/category_color.dart';
import '../../empty_state_placeholder.dart';
import '../../fetch_error.dart';
import 'sankey_drill.dart';
import 'sankey_hit.dart';
import 'sankey_layout.dart';
import 'sankey_model.dart';
import 'sankey_painter.dart';

/// Emitted when the user taps a node or a link in the chart.
class SankeyTapDetails {
  final String? nodeId;
  final String? sourceId;
  final String? targetId;
  final double amount;

  const SankeyTapDetails.node(String id, this.amount)
    : nodeId = id,
      sourceId = null,
      targetId = null;

  const SankeyTapDetails.link(this.sourceId, this.targetId, this.amount)
    : nodeId = null;
}

/// A pannable/zoomable Sankey cash-flow chart backed by a `ReportFlowResult`.
/// Layout is computed once per (data, size) via [computeSankeyLayout] and
/// painted with [SankeyPainter]; tapping a node or ribbon calls [onTap] with
/// enough context (ids + amount) for the caller to open a matching
/// transaction list.
class SankeyChart extends StatefulWidget {
  final ReportFlowResult flow;
  final double height;
  final void Function(SankeyTapDetails details)? onTap;

  /// Whether pan AND pinch-zoom are enabled. Left `true` for the fullscreen
  /// view (which owns the whole screen, so there's no ancestor scroll
  /// gesture to fight over, and no risk of getting stuck zoomed/panned with
  /// no way back). The inline embed sets this `false` since it sits inside a
  /// vertical `ListView`: a one-finger pan drag is ambiguous between "pan
  /// the chart" and "scroll the tab" (the list usually wins), and letting
  /// pinch-zoom stay on its own left users able to zoom in with no way to
  /// pan back to center — a dead end. So the inline chart is a fixed,
  /// tap-only preview of the *whole* diagram; "Expand" is the one true way
  /// to pan/zoom.
  final bool interactive;

  /// Horizontal inset for the INCOME/EXPENSES header row only — the
  /// diagram itself always spans the full width. Zero for the inline embed
  /// (its outer caller already pads the whole card), non-zero for the
  /// fullscreen page so the labels don't sit flush against the screen
  /// edges/notch.
  final EdgeInsets headerPadding;

  /// Which split page (0 = sadaqah, 1 = income, 2 = expenses) was active in
  /// the inline preview when the fullscreen view was opened. The fullscreen
  /// view itself is never split into pages — it always shows the whole flow
  /// (income -> hub -> expenses) in one diagram, zoomed out to fit the
  /// viewport — this is
  /// only used so the fullscreen page can be built with that context if ever
  /// needed.
  ///
  /// Defaults to 1 (income) rather than 0: sadaqah sits to income's LEFT —
  /// "the essence of income" the user swipes back to, not the page that
  /// greets them — so income is always what a freshly-opened chart lands on.
  final int initialSplitPage;

  /// The query to re-fetch [flow] with when the user expands to fullscreen,
  /// via [reportFlowProvider] — set to a copy of the inline preview's own
  /// query with `limit: kFullFlowLimit` (see `CashFlowTab`). `null` (the
  /// default, and always the case for the fullscreen instance itself, which
  /// never re-expands further) means the fullscreen view just reuses [flow]
  /// as-is, same as before this existed.
  ///
  /// This exists because [flow] is fetched once, capped to a small default
  /// limit so the compact swipeable preview stays legible — the fullscreen
  /// view has a whole pannable/zoomable screen to work with and shouldn't
  /// still be truncated to a handful of categories plus an "Other" bucket.
  final ReportQuery? expandedQuery;

  /// The query to read a tapped category's subcategories with (its month and tag scope, and the
  /// same `limit` as [flow] so the folded "Other" bucket names the same tail). When set — on the
  /// fullscreen view only — tapping an income, expense or sadaqah category zooms onto it and shows
  /// how its subcategories flow in or out (see [sankeyDrillTarget]); when null a tap only
  /// highlights.
  final ReportQuery? drillQuery;

  const SankeyChart({
    super.key,
    required this.flow,
    this.height = 420,
    this.onTap,
    this.interactive = true,
    this.headerPadding = EdgeInsets.zero,
    this.initialSplitPage = 1,
    this.expandedQuery,
    this.drillQuery,
  });

  @override
  State<SankeyChart> createState() => _SankeyChartState();
}

/// The category the fullscreen view has zoomed onto: the node that was tapped and what it opens.
typedef _Focus = ({SankeyNode node, SankeyDrillTarget target});

/// How long the zoom onto a category (and back out of it) takes.
const _kFocusDuration = Duration(milliseconds: 520);

/// How far the preview's Expand button sits from the diagram's bars, on each side.
const _kExpandButtonInset = 10.0;

/// The summary strip / focus header above the diagram is one fixed height, so the diagram below
/// it is the same size in both and the zoom's geometry never shifts under it.
const _kStripHeight = 64.0;

/// Sizing for the fullscreen overview and the focus layout alike, so a bar keeps its column and its
/// scale when the view zooms between them. Every node is on one shared scale (`globalColumnScale`), so
/// a bar's height reflects its real amount; its smallest bar is 12px with 8px between bars — a label
/// needs ~19px, so a tail of tiny categories has each label beside its own bar instead of the whole
/// stack being squeezed against the bottom edge (a 4px floor left labels needing three times the room
/// the bars took). A tiny bar drawn taller than its share is the usual Sankey trade for legibility;
/// its ribbon stays true to its amount.
const _fullscreenOptions = SankeyLayoutOptions(
  globalColumnScale: true,
  minNodeHeight: 12,
  nodeGap: 8,
);

class _SankeyChartState extends State<SankeyChart>
    with TickerProviderStateMixin {
  late final PageController _pageController = PageController(
    initialPage: widget.initialSplitPage,
  );
  final TransformationController _transformationController =
      TransformationController();
  String? _selectedId;
  late int _activePage = widget.initialSplitPage;

  /// 0 = the whole diagram, 1 = zoomed onto [_focus]. Runs forward on a tap and back on Back.
  late final AnimationController _focusAnim = AnimationController(
    vsync: this,
    duration: _kFocusDuration,
  );
  _Focus? _focus;

  /// The highlighted node or ribbon *inside* the focus view — separate from [_selectedId], which
  /// keeps highlighting the tapped bar in the overview underneath while it zooms.
  String? _focusSelectedId;

  /// The pulse of a loading focus view's placeholder bars. Runs only while a category is open.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// When the last tap on empty space landed, for the double-tap reset.
  final Stopwatch _sinceEmptyTap = Stopwatch();

  /// Where each diagram's labels were last drawn (filled by its painter), so a tap on a label counts
  /// as a tap on its bar.
  final Map<String, Rect> _overviewLabels = {};
  final Map<String, Rect> _focusLabels = {};

  @override
  void initState() {
    super.initState();
    _focusAnim.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && _focus != null && mounted) {
        _pulse.stop();
        setState(() {
          _focus = null;
          _selectedId = null;
          _focusSelectedId = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    _focusAnim.dispose();
    _transformationController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _enterFocus(SankeyNode node, SankeyDrillTarget target) {
    // A pinch-zoomed overview would put the tapped bar somewhere the zoom's geometry does not
    // expect; the zoom onto a category starts from the diagram as laid out.
    _transformationController.value = Matrix4.identity();
    setState(() {
      _focus = (node: node, target: target);
      _focusSelectedId = null;
    });
    _focusAnim.forward(from: 0);
  }

  void _exitFocus() => _focusAnim.reverse();

  double _slotX(SankeyLayout layout, int column, double width) =>
      layout.columnCount <= 1
      ? 0.0
      : column *
            (width - SankeyPainter.nodeThickness) /
            (layout.columnCount - 1);

  /// A tap anywhere on a category counts as a tap on the category: its bar (with a little margin), its
  /// label, or the ribbon that joins it to the pool. Bars first, then labels (which sit over the
  /// ribbons), then ribbons. In the overview a tap on a category opens it; in the focus view a tap only
  /// highlights.
  void _handleTapUp(
    TapUpDetails details,
    SankeyLayout layout,
    BoxConstraints constraints, {
    bool inFocus = false,
  }) {
    final position = details.localPosition;
    final width = constraints.maxWidth;

    SankeyNode? hit;
    for (final node in layout.nodes) {
      if (node.alpha < 0.5)
        continue; // a bar that has faded out is not there to tap
      final x = node.x ?? _slotX(layout, node.column, width);
      final rect = Rect.fromLTWH(
        x,
        node.top,
        SankeyPainter.nodeThickness,
        node.height,
      );
      // Widen the hit box horizontally so a slightly-off tap still lands.
      if (rect.inflate(8).contains(position)) {
        hit = node;
        break;
      }
    }
    if (hit == null) {
      for (final entry in (inFocus ? _focusLabels : _overviewLabels).entries) {
        if (entry.value.contains(position)) {
          hit = layout.nodeById(entry.key);
          break;
        }
      }
    }
    if (hit != null) {
      _tapNode(hit, inFocus);
      return;
    }

    for (final link in layout.links) {
      if (link.alpha < 0.5) continue;
      final sourceX =
          link.sourceX ??
          _slotX(layout, link.sourceColumn, width) +
              SankeyPainter.nodeThickness;
      final targetX = link.targetX ?? _slotX(layout, link.targetColumn, width);
      final band = sankeyLinkBandAt(link, position.dx, sourceX, targetX);
      if (band == null) continue;
      // A thin ribbon is still a target: at least 8px to land on.
      final pad = math.max(0.0, (8 - (band.bottom - band.top)) / 2);
      if (position.dy >= band.top - pad && position.dy <= band.bottom + pad) {
        _tapLink(link, layout, inFocus);
        return;
      }
    }

    setState(() {
      if (inFocus) {
        _focusSelectedId = null;
      } else {
        _selectedId = null;
      }
    });
    // A double tap on empty space snaps a pinched/panned overview back — the safety net for leaving
    // it zoomed away from its default view. Detected here rather than with `onDoubleTap`, which makes
    // the framework hold back every single tap until the double-tap window has passed: a tap on a
    // bar opens a category, and that must not wait a third of a second.
    if (!inFocus && widget.interactive) {
      final isDouble =
          _sinceEmptyTap.isRunning && _sinceEmptyTap.elapsedMilliseconds < 300;
      if (isDouble) {
        _transformationController.value = Matrix4.identity();
        _sinceEmptyTap.stop();
      } else {
        _sinceEmptyTap
          ..reset()
          ..start();
      }
    }
  }

  void _tapNode(SankeyNode node, bool inFocus) {
    if (inFocus) {
      // Inside a category there is no further level: a tap just highlights.
      setState(() => _focusSelectedId = 'node:${node.id}');
      return;
    }
    setState(() => _selectedId = 'node:${node.id}');
    widget.onTap?.call(SankeyTapDetails.node(node.id, node.value));
    final target = widget.interactive && widget.drillQuery != null
        ? sankeyDrillTarget(node)
        : null;
    if (target != null) _enterFocus(node, target);
  }

  void _tapLink(SankeyLink link, SankeyLayout layout, bool inFocus) {
    final id = 'link:${link.sourceId}->${link.targetId}';
    if (inFocus) {
      setState(() => _focusSelectedId = id);
      return;
    }
    setState(() => _selectedId = id);
    widget.onTap?.call(
      SankeyTapDetails.link(link.sourceId, link.targetId, link.value),
    );
    if (!widget.interactive || widget.drillQuery == null) return;
    // A category's ribbon — the one joining it to the pool — is part of the category.
    for (final end in [link.sourceId, link.targetId]) {
      final node = layout.nodeById(end);
      final target = node == null ? null : sankeyDrillTarget(node);
      if (node != null && target != null) {
        setState(() => _selectedId = 'node:${node.id}');
        _enterFocus(node, target);
        return;
      }
    }
  }

  void _animateToPage(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _openFullscreen(BuildContext context) {
    // Push on the root navigator, not the ambient Reports tab's nested
    // branch navigator (this screen lives inside a `StatefulShellBranch`
    // under `ScaffoldWithNavBar`) — otherwise the route stacks under the
    // shell's persistent floating bottom nav bar instead of covering it.
    //
    // The fullscreen page is itself a `SankeyChart` (with `interactive:
    // true`, so it renders the whole income -> hub -> expenses flow — no
    // income/expense tabs — rather than a split page), opened with `initialSplitPage:
    // _activePage` so it starts on whichever half was showing in the
    // preview. Rather than trying to animate the diagram itself between
    // the two different-shaped layouts (a half vs. the whole flow), the
    // whole fullscreen screen just uses `MaterialPageRoute`'s built-in
    // `fullscreenDialog` transition — the same modal-presentation
    // animation (and platform adaptiveness: a real slide-up-over-the-page
    // on iOS via `CupertinoPageTransitionsBuilder`, the app's normal
    // Android transition otherwise) every other fullscreen dialog/sheet in
    // the app already uses, rather than a bespoke curve here.
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('Cash flow'),
            leading: IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          body: SafeArea(
            child: widget.expandedQuery == null
                ? _fullscreenChart(context, widget.flow)
                // Render instantly with the already-loaded (capped) flow,
                // then swap to the fuller one the moment it arrives — no
                // spinner/blank flash, since there's always something
                // decent to show immediately. A fetch error just leaves the
                // capped flow up rather than blocking the whole screen.
                : Consumer(
                    builder: (context, ref, child) {
                      final expanded = ref.watch(
                        reportFlowProvider(widget.expandedQuery!),
                      );
                      return _fullscreenChart(
                        context,
                        expanded.when(
                          data: (full) => full,
                          loading: () => widget.flow,
                          error: (_, _) => widget.flow,
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  Widget _fullscreenChart(BuildContext context, ReportFlowResult flow) {
    return SankeyChart(
      flow: flow,
      height: MediaQuery.of(context).size.height - 80,
      onTap: widget.onTap,
      headerPadding: const EdgeInsets.symmetric(horizontal: 20),
      initialSplitPage: _activePage,
      // The fullscreen view can open a category: it reads its subcategories with the preview's own
      // query (its month and tags, at the fuller limit this view's flow was fetched with).
      drillQuery: widget.expandedQuery,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.nc;

    // The backend always emits the `hub:income` node (even with a zero
    // total), so `nodes.isEmpty` never actually fires — a month with no
    // income and no expenses still comes back as a single hub node with no
    // links. `links.isEmpty` is the real "nothing to show" signal: it's only
    // populated from income buckets, expense buckets, or a positive savings
    // carry-over (see `ReportsService.getFlow`), all three of which are
    // absent exactly when there's genuinely no data for the range.
    if (widget.flow.links.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: const Center(
          child: EmptyStatePlaceholder(
            icon: Icons.account_tree_outlined,
            title: 'No cash flow for this month',
            subtitle:
                'Once you have income or expenses in this range, they\'ll show up here as a flow.',
          ),
        ),
      );
    }

    if (widget.interactive) {
      // Fullscreen: income categories merging into one hub that fans out
      // to the expense categories — never divided into income/expense
      // tabs — zoomed out to fit the viewport and pannable/zoomable from
      // there.
      final joined = _fullscreenFlow(widget.flow);
      if (joined.links.isEmpty) {
        return SizedBox(
          height: widget.height,
          child: const Center(
            child: EmptyStatePlaceholder(
              icon: Icons.account_tree_outlined,
              title: 'Nothing to connect this month',
              subtitle:
                  'This view follows income out to where it went, so it needs some income in the month.',
            ),
          ),
        );
      }
      final focus = _focus;
      return PopScope(
        // The system back gesture first steps out of a category, and only then leaves the screen.
        // (The close button pops the route directly and is not held up by this.)
        canPop: focus == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _exitFocus();
        },
        child: SizedBox(
          height: widget.height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: widget.headerPadding,
                child: SizedBox(
                  height: _kStripHeight,
                  // Swapped at once: a cross-fade held both up together, their text overlapping for
                  // the first frames of the zoom.
                  child: focus == null
                      ? _SummaryStrip(
                          key: const ValueKey('sankey-strip'),
                          flow: joined,
                        )
                      : _FocusHeader(
                          key: const ValueKey('sankey-focus-header'),
                          flow: joined,
                          node: focus.node,
                          inbound: focus.target.inbound,
                          onBack: _exitFocus,
                        ),
                ),
              ),
              Expanded(child: _buildInteractiveDiagram(joined, theme)),
            ],
          ),
        ),
      );
    }

    final halves = _splitFlow(widget.flow);
    final pages = [halves.sadaqah, halves.income, halves.expense];

    return SizedBox(
      height: widget.height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A single combined header: a segmented INCOME/EXPENSES toggle
          // whose active-side pill tracks the `PageView`'s live scroll
          // position (see `_SplitHeader`), doing the job of both a section
          // label and a page indicator at once — replacing what used to be
          // a separate static label row up here plus a row of dots below
          // the chart.
          Padding(
            padding: widget.headerPadding,
            child: _SplitHeader(
              pageController: _pageController,
              activePage: _activePage,
              onSelectPage: _animateToPage,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Stack(
              children: [
                PageView(
                  controller: _pageController,
                  physics: const BouncingScrollPhysics(),
                  onPageChanged: (page) => setState(() => _activePage = page),
                  children: [
                    for (var i = 0; i < pages.length; i++)
                      _buildPage(pages[i], i, theme),
                  ],
                ),
                // Expand affordance. Inset from the corner (rather than
                // flush against it) so it reads as an intentional floating
                // control that belongs to the chart, not a stray element
                // clipped at its edge. The diagram's bars are themselves
                // `verticalInset` below this box's top but flush with its
                // right edge, so the top offset adds that in: the button is
                // `_kExpandButtonInset` from the bars on both sides.
                Positioned(
                  top:
                      SankeyLayoutOptions().verticalInset + _kExpandButtonInset,
                  right: _kExpandButtonInset,
                  child: _ExpandButton(onTap: () => _openFullscreen(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The fullscreen diagram: the whole flow, pannable and zoomable — and, when a category has been
  /// tapped, the zoom onto it.
  Widget _buildInteractiveDiagram(ReportFlowResult data, NafiaThemeExt theme) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 300.0;
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : widget.height;
        final overview = computeSankeyLayout(
          nodes: data.nodes,
          links: data.links,
          width: width,
          height: height,
          options: _fullscreenOptions,
        );

        final focus = _focus;
        if (focus == null) {
          return _interactiveView(
            overview,
            data,
            theme,
            constraints,
            width: width,
            height: height,
          );
        }
        return _buildFocusScene(
          focus: focus,
          overview: overview,
          data: data,
          theme: theme,
          constraints: constraints,
          width: width,
          height: height,
        );
      },
    );
  }

  /// The zoom onto a category, and the view once there. **One picture the whole way**: the overview's
  /// layout and the focus layout are the same shapes in the same column slots, so
  /// [lerpSankeyLayouts] moves the one into the other — the pool moves aside, the tapped category's
  /// bar grows into its place, its subcategories unfold out of it — and this draws each frame of
  /// that. (Two layers cross-faded, which this replaced, left a pale frame half way where neither
  /// picture read.) Once it has arrived it is the plain focus layout, tappable.
  ///
  /// The subcategories come from [reportSubcategoriesProvider] — the Reports pie's own — read here
  /// (not in the caller, which has no provider scope of its own) so nothing is fetched until a
  /// category is tapped.
  Widget _buildFocusScene({
    required _Focus focus,
    required SankeyLayout overview,
    required ReportFlowResult data,
    required NafiaThemeExt theme,
    required BoxConstraints constraints,
    required double width,
    required double height,
  }) {
    return Consumer(
      builder: (context, ref, _) {
        final key = (
          query: widget.drillQuery!.copyWith(
            flow: focus.target.flow,
            groupBy: ReportGroupBy.category,
          ),
          bucketId: focus.target.bucketId,
        );
        final async = ref.watch(reportSubcategoriesProvider(key));
        final loading = async.isLoading && !async.hasValue;
        final failed = async.hasError && !async.hasValue;
        final pieces = loading
            ? null
            : (async.value ??
                  ReportBreakdown(
                    total: 0,
                    currency: data.currency,
                    hasData: false,
                    incomplete: false,
                    buckets: const [],
                  ));

        final tapped = overview.nodeById(focus.node.id) ?? focus.node;
        final flow = buildSankeyFocusFlow(
          node: tapped,
          target: focus.target,
          pieces: pieces,
          baseColor: parseCategoryColor(tapped.colorHex, theme.textMuted),
          currency: data.currency,
        );
        final layout = computeSankeyLayout(
          nodes: flow.nodes,
          links: flow.links,
          width: width,
          height: height,
          options: _fullscreenOptions,
        );
        final incomplete = data.incomplete || (pieces?.incomplete ?? false);
        // The placeholder bars pulse only while they are there: a controller left repeating would keep
        // the frame clock (and any test's `pumpAndSettle`) busy for as long as a category is open.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (loading && !_pulse.isAnimating) {
            _pulse.repeat(reverse: true);
          } else if (!loading && _pulse.isAnimating) {
            _pulse.stop();
          }
        });
        final typeface = DefaultTextStyle.of(context).style;

        Widget diagram(
          SankeyLayout l, {
          String? selected,
          Map<String, Rect>? labels,
          required double pulse,
        }) => RepaintBoundary(
          child: _SankeyDiagram(
            layout: l,
            defaultNodeColor: theme.textMuted,
            labelColor: theme.textPrimary,
            labelBackground: theme.scaffold,
            baseTextStyle: typeface,
            // The category's own amount is known from the start (only the nameless placeholder bars
            // are unlabelled while loading), so its label does not change shape when data lands.
            formatValue: incomplete
                ? null
                : (v) => formatAmount(v, data.currency, decimalDigits: 0),
            selectedId: selected,
            pinnedNodeId: tapped.id,
            placeholderOpacity: pulse,
            labelRects: labels,
            // The category ends up on the middle line; its label stays on the side it was on while
            // it travelled there (an income category comes in from the left).
            middleLabelOnRight: focus.target.inbound,
            size: Size(width, height),
          ),
        );

        return Stack(
          children: [
            AnimatedBuilder(
              animation: Listenable.merge([_focusAnim, _pulse]),
              builder: (context, _) {
                final v = _focusAnim.value;
                final pulse =
                    0.35 + 0.4 * Curves.easeInOut.transform(_pulse.value);
                if (_focusAnim.status == AnimationStatus.completed) {
                  return GestureDetector(
                    onTapUp: (details) => _handleTapUp(
                      details,
                      layout,
                      constraints,
                      inFocus: true,
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: KeyedSubtree(
                        key: ValueKey(
                          loading
                              ? 'sankey-focus-loading'
                              : 'sankey-focus-loaded',
                        ),
                        child: diagram(
                          layout,
                          selected: _focusSelectedId,
                          labels: _focusLabels,
                          pulse: pulse,
                        ),
                      ),
                    ),
                  );
                }
                final scene = lerpSankeyLayouts(
                  from: overview,
                  to: layout,
                  focusNodeId: tapped.id,
                  t: Curves.easeInOutCubic.transform(v),
                );
                return IgnorePointer(
                  child: diagram(scene, labels: _focusLabels, pulse: pulse),
                );
              },
            ),
            if (failed)
              AnimatedBuilder(
                animation: _focusAnim,
                builder: (context, child) =>
                    _focusAnim.value > 0.9 ? child! : const SizedBox.shrink(),
                child: Center(
                  child: SizedBox(
                    width: 280,
                    child: FetchErrorState(
                      title: "Couldn't load the subcategories.",
                      onRetry: () =>
                          ref.invalidate(reportSubcategoriesProvider(key)),
                    ),
                  ),
                ),
              ),
            if (!failed &&
                pieces != null &&
                !pieces.buckets.any((b) => b.amount > 0))
              AnimatedBuilder(
                animation: _focusAnim,
                builder: (context, child) =>
                    _focusAnim.value > 0.9 ? child! : const SizedBox.shrink(),
                child: Align(
                  alignment: Alignment.center,
                  child: Text(
                    'No subcategories this month',
                    style: TextStyle(fontSize: 13, color: theme.textMuted),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// The idle fullscreen diagram: the whole flow, pannable and zoomable.
  Widget _interactiveView(
    SankeyLayout layout,
    ReportFlowResult data,
    NafiaThemeExt theme,
    BoxConstraints constraints, {
    required double width,
    required double height,
  }) {
    return InteractiveViewer(
      transformationController: _transformationController,
      minScale: 0.8,
      maxScale: 3.0,
      boundaryMargin: const EdgeInsets.all(40),
      child: GestureDetector(
        onTapUp: (details) => _handleTapUp(details, layout, constraints),
        child: RepaintBoundary(
          child: _SankeyDiagram(
            layout: layout,
            defaultNodeColor: theme.textMuted,
            labelColor: theme.textPrimary,
            // Labels sit on a soft pill of the page's own colour so they read over the ribbons, and in
            // the app's own typeface. Amounts under a name only when every one is a real figure: an
            // incomplete flow drops currencies, so its amounts would be understated.
            labelBackground: theme.scaffold,
            baseTextStyle: DefaultTextStyle.of(context).style,
            formatValue: data.incomplete
                ? null
                : (v) => formatAmount(v, data.currency, decimalDigits: 0),
            selectedId: _selectedId,
            labelRects: _overviewLabels,
            size: Size(width, height),
          ),
        ),
      ),
    );
  }

  /// The preview's diagram for one split half — a fixed view of its current half. A tap anywhere on
  /// it expands to the fullscreen view, the one place to pan/zoom or open a category (see
  /// [_buildInteractiveDiagram]): at this size a selection would only dim a chart too small to read
  /// one in, so nothing here is selectable.
  Widget _buildDiagramView(ReportFlowResult data, NafiaThemeExt theme) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 300.0;
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : widget.height;
        final layout = computeSankeyLayout(
          nodes: data.nodes,
          links: data.links,
          width: width,
          height: height,
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openFullscreen(context),
          child: RepaintBoundary(
            child: _SankeyDiagram(
              layout: layout,
              defaultNodeColor: theme.textMuted,
              labelColor: theme.textPrimary,
              // Labels sit on a soft pill of the page's own colour so they read over the ribbons, and
              // in the app's own typeface. Amounts under a name only when every one is a real figure:
              // an incomplete flow drops currencies, so its amounts would be understated.
              labelBackground: theme.scaffold,
              baseTextStyle: DefaultTextStyle.of(context).style,
              formatValue: data.incomplete
                  ? null
                  : (v) => formatAmount(v, data.currency, decimalDigits: 0),
              selectedId: null,
              size: Size(width, height),
            ),
          ),
        );
      },
    );
  }

  /// One split page (sadaqah-only, income-only, or expense-only, per
  /// [_splitFlow]) at [index] in the preview's `PageView`. Only the sadaqah
  /// page (index 0) can come back with no links at all — everyone has some
  /// income and, structurally, the backend never omits the hub — so it gets
  /// an inline placeholder instead of an empty canvas. This only applies to
  /// this minimized/split preview: the fullscreen view never draws sadaqah at
  /// all.
  Widget _buildPage(ReportFlowResult half, int index, NafiaThemeExt theme) {
    if (index == 0 && half.links.isEmpty) {
      return const Center(
        child: EmptyStatePlaceholder(
          icon: Icons.volunteer_activism_outlined,
          title: 'No sadaqah this month',
          subtitle:
              'Charitable transactions and donations will show up here as their own branch of your income.',
        ),
      );
    }
    return _buildDiagramView(half, theme);
  }
}

/// The fullscreen diagram's graph: the whole flow the server sends — income categories on the
/// left, all merging into one hub (a single vertical bar), which fans out to the expense
/// categories, the sadaqah branch and savings on the right. That is the shape of the money: it
/// comes from several places, becomes one pool, and goes to several places.
///
/// It used to skip the hub and draw every income category into every expense category, on the
/// argument that money is fungible and so any split is as honest as another. It was — and it drew
/// `income × expenses` crossing ribbons (4 × 26 in one real month), which read as noise, and it
/// asked the reader to trust an attribution the data never made. The hub says the same thing
/// (this money all mixes) with one ribbon per category instead of a mesh, and every ribbon is a
/// figure the server reports (bar the one derived below).
///
/// Sizing is the layout's job (`SankeyLayoutOptions.globalColumnScale`): one scale across all three
/// columns, so the hub is exactly as tall as what flows through it.
///
/// When spending outruns income the hub pays out more than came in, and drawn as-is the bar would
/// be fed at its top and empty below — the bulk of the picture flowing out of nowhere. So the
/// shortfall is drawn as one more source on the left, **Overspent**, sized `out − in`, feeding the
/// hub: the bar is full, the two sides balance, and the shortfall reads as what it is — money that
/// came from somewhere other than this month's income (savings, debt). It is derived here, not
/// reported by the server, and labelled as such. A shortfall of under half a cent is rounding, not
/// an overspend.
///
/// Empty buckets are dropped (a zero-height bar is noise). Returns a flow with no links when there
/// is no income to follow — spending with nothing flowing into it is not a flow.
ReportFlowResult _fullscreenFlow(ReportFlowResult flow) {
  final hasIncome = flow.nodes.any((n) => n.kind == 'income' && n.total > 0);
  if (!hasIncome) {
    return ReportFlowResult(
      currency: flow.currency,
      incomplete: flow.incomplete,
      nodes: const [],
      links: const [],
    );
  }

  final links = flow.links.where((l) => l.amount > 0).toList();
  final linked = {
    for (final l in links) ...[l.source, l.target],
  };
  final nodes = flow.nodes.where((n) => linked.contains(n.id)).toList();

  final hub = nodes.where((n) => n.kind == 'hub').firstOrNull;
  if (hub != null) {
    final inflow = links
        .where((l) => l.target == hub.id)
        .fold<double>(0, (sum, l) => sum + l.amount);
    final outflow = links
        .where((l) => l.source == hub.id)
        .fold<double>(0, (sum, l) => sum + l.amount);
    final shortfall = outflow - inflow;
    if (shortfall > 0.005) {
      nodes.add(
        ReportFlowNode(
          id: overspentNodeId,
          name: 'Overspent',
          kind: 'overspent',
          total: shortfall,
        ),
      );
      links.add(
        ReportFlowLink(
          source: overspentNodeId,
          target: hub.id,
          amount: shortfall,
        ),
      );
    }
  }

  return ReportFlowResult(
    currency: flow.currency,
    incomplete: flow.incomplete,
    nodes: nodes,
    links: links,
  );
}

/// The id of the derived "Overspent" source node (see [_fullscreenFlow]).
@visibleForTesting
const overspentNodeId = 'node:overspent';

/// Splits [flow] into a sadaqah-only half (hub → sadaqah categories/
/// donations), an income-only half (income sources → hub), and an
/// expense-only half (hub → expense categories/savings), for the
/// three-page swipeable preview layout (see
/// [_SankeyChartState._buildPage]). The hub node is duplicated into every
/// half as the shared anchor node; the backend only ever produces one
/// income column and one outflow column (expense + sadaqah, both fanning
/// out from the same hub) flanking it (see `ReportsService.getFlow`), so
/// this simple kind-based split covers every case the API can actually
/// return. Sadaqah is never folded into the expense half — that's the
/// whole point: it flows from income but isn't spending (see
/// `CategoryFlow.SADAQAH`).
({ReportFlowResult sadaqah, ReportFlowResult income, ReportFlowResult expense})
_splitFlow(ReportFlowResult flow) {
  ReportFlowNode? hub;
  for (final node in flow.nodes) {
    if (node.kind == 'hub') {
      hub = node;
      break;
    }
  }
  final hubNodes = hub == null ? const <ReportFlowNode>[] : [hub];

  final incomeNodes = [
    ...hubNodes,
    ...flow.nodes.where((n) => n.kind == 'income'),
  ];
  final incomeLinks = hub == null
      ? const <ReportFlowLink>[]
      : flow.links.where((l) => l.target == hub!.id).toList();

  final expenseNodes = [
    ...hubNodes,
    ...flow.nodes.where((n) => n.kind == 'category' || n.kind == 'savings'),
  ];
  final expenseLinks = hub == null
      ? const <ReportFlowLink>[]
      : flow.links
            .where((l) => l.source == hub!.id && l.target != hub.id)
            .where(
              (l) => flow.nodes.any(
                (n) => n.id == l.target && n.kind != 'sadaqah',
              ),
            )
            .toList();

  final sadaqahNodes = [
    ...hubNodes,
    ...flow.nodes.where((n) => n.kind == 'sadaqah'),
  ];
  final sadaqahLinks = hub == null
      ? const <ReportFlowLink>[]
      : flow.links
            .where((l) => l.source == hub!.id)
            .where(
              (l) => flow.nodes.any(
                (n) => n.id == l.target && n.kind == 'sadaqah',
              ),
            )
            .toList();

  return (
    sadaqah: ReportFlowResult(
      currency: flow.currency,
      incomplete: flow.incomplete,
      nodes: sadaqahNodes,
      links: sadaqahLinks,
    ),
    income: ReportFlowResult(
      currency: flow.currency,
      incomplete: flow.incomplete,
      nodes: incomeNodes,
      links: incomeLinks,
    ),
    expense: ReportFlowResult(
      currency: flow.currency,
      incomplete: flow.incomplete,
      nodes: expenseNodes,
      links: expenseLinks,
    ),
  );
}

/// Combined sadaqah/income/expenses page indicator and section header.
/// Replaces what used to be a static label row above the chart plus a
/// separate row of dot indicators below it with one animated segmented
/// control that does both jobs: an active-side pill that visibly *slides*
/// along with the `PageView`'s live drag position (not just snapping at
/// each page boundary), and labels that double as direct tap targets to
/// jump to a page. Ordered SADAQAH | INCOME | EXPENSES to match the
/// PageView's left-to-right order (see [_splitFlow]/[_SankeyChartState]).
class _SplitHeader extends StatelessWidget {
  static const _labels = ['SADAQAH', 'INCOME', 'EXPENSES'];

  final PageController pageController;
  final int activePage;
  final ValueChanged<int> onSelectPage;

  const _SplitHeader({
    required this.pageController,
    required this.activePage,
    required this.onSelectPage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.nc;
    final segmentCount = _labels.length;
    return SizedBox(
      height: 32,
      child: AnimatedBuilder(
        animation: pageController,
        builder: (context, _) {
          final maxPage = (segmentCount - 1).toDouble();
          final page = pageController.hasClients && pageController.page != null
              ? pageController.page!.clamp(0.0, maxPage)
              : activePage.toDouble();
          return LayoutBuilder(
            builder: (context, constraints) {
              final segmentWidth = constraints.maxWidth / segmentCount;
              return Stack(
                children: [
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: page * segmentWidth,
                    width: segmentWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.muted,
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < segmentCount; i++)
                        Expanded(
                          child: _segment(context, theme, _labels[i], i, page),
                        ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _segment(
    BuildContext context,
    NafiaThemeExt theme,
    String label,
    int index,
    double page,
  ) {
    final proximity = (1 - (page - index).abs()).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelectPage(index),
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: Color.lerp(theme.textMuted, theme.textPrimary, proximity),
          ),
        ),
      ),
    );
  }
}

/// The painted chart itself — no gestures, no scroll/zoom viewport — so it
/// has a fixed, self-contained appearance suitable for both normal display
/// and being smoothly scaled wholesale during a `Hero` flight between the
/// preview and the fullscreen view.
class _SankeyDiagram extends StatelessWidget {
  final SankeyLayout layout;
  final Color defaultNodeColor;
  final Color labelColor;
  final Color labelBackground;
  final TextStyle baseTextStyle;
  final String Function(double value)? formatValue;
  final String? selectedId;

  /// A bar that stays at full strength whatever [selectedId] dims — the category a focus view is
  /// about.
  final String? pinnedNodeId;

  /// The pulse of the placeholder bars of a loading focus view.
  final double placeholderOpacity;

  /// Filled by the painter with where each label pill was drawn, so a tap on a label can count as a
  /// tap on its bar.
  final Map<String, Rect>? labelRects;

  /// See [SankeyPainter.middleLabelOnRight].
  final bool middleLabelOnRight;
  final Size size;

  const _SankeyDiagram({
    required this.layout,
    required this.defaultNodeColor,
    required this.labelColor,
    required this.labelBackground,
    required this.baseTextStyle,
    required this.formatValue,
    required this.selectedId,
    required this.size,
    this.pinnedNodeId,
    this.placeholderOpacity = 1,
    this.labelRects,
    this.middleLabelOnRight = false,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: size,
    painter: SankeyPainter(
      layout: layout,
      defaultNodeColor: defaultNodeColor,
      labelColor: labelColor,
      labelBackground: labelBackground,
      baseTextStyle: baseTextStyle,
      formatValue: formatValue,
      selectedId: selectedId,
      pinnedNodeId: pinnedNodeId,
      placeholderOpacity: placeholderOpacity,
      labelRects: labelRects,
      middleLabelOnRight: middleLabelOnRight,
    ),
  );
}

/// Money in, what is left, money out — the whole diagram in three figures, above it, so the
/// picture below has something to be read against. In is the income categories' total, out is
/// spending plus what was given as sadaqah; the middle is their difference, named for what it is
/// (Saved, or Overspent). Every figure blanks to `—` when the flow is incomplete, like everywhere
/// else money is shown.
class _SummaryStrip extends StatelessWidget {
  final ReportFlowResult flow;

  const _SummaryStrip({super.key, required this.flow});

  @override
  Widget build(BuildContext context) {
    final theme = context.nc;
    double total(bool Function(ReportFlowNode) test) =>
        flow.nodes.where(test).fold<double>(0, (sum, n) => sum + n.total);
    final moneyIn = total((n) => n.kind == 'income');
    final moneyOut = total((n) => n.kind == 'category' || n.kind == 'sadaqah');
    final net = moneyIn - moneyOut;
    final overspent = net < -0.005;

    String money(double v) => flow.incomplete
        ? '—'
        : formatAmount(v.abs(), flow.currency, decimalDigits: 0);

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: _Stat(
              label: 'MONEY IN',
              value: money(moneyIn),
              align: CrossAxisAlignment.start,
              color: theme.textPrimary,
            ),
          ),
          Expanded(
            child: _Stat(
              label: overspent ? 'OVERSPENT' : 'SAVED',
              value: money(net),
              align: CrossAxisAlignment.center,
              color: flow.incomplete
                  ? theme.textPrimary
                  : (overspent ? NafiaColors.negative : NafiaColors.positive),
            ),
          ),
          Expanded(
            child: _Stat(
              label: 'MONEY OUT',
              value: money(moneyOut),
              align: CrossAxisAlignment.end,
              color: theme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// What the strip becomes while a category is open: a Back chip, and the category's name with its
/// amount and its share of money in (an income category) or out (an expense or sadaqah one). Set from
/// the tapped node, not from anything loaded, so it is right the moment the zoom begins.
class _FocusHeader extends StatelessWidget {
  final ReportFlowResult flow;
  final SankeyNode node;
  final bool inbound;
  final VoidCallback onBack;

  const _FocusHeader({
    super.key,
    required this.flow,
    required this.node,
    required this.inbound,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.nc;
    double total(bool Function(ReportFlowNode) test) =>
        flow.nodes.where(test).fold<double>(0, (sum, n) => sum + n.total);
    final whole = inbound
        ? total((n) => n.kind == 'income')
        : total((n) => n.kind == 'category' || n.kind == 'sadaqah');

    String detail() {
      if (flow.incomplete) return '—';
      final amount = formatAmount(node.value, flow.currency, decimalDigits: 0);
      if (whole <= 0) return amount;
      final pct = node.value / whole * 100;
      final share = pct > 0 && pct < 1 ? '<1%' : '${pct.round()}%';
      return '$amount · $share of money ${inbound ? 'in' : 'out'}';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back to all cash flow',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBack,
              // The touch target is the usual 44px; what is drawn inside it is a slim outlined chip, so
              // the control reads as light as the label it carries rather than as a slab.
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.only(left: 10, right: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: theme.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 11,
                          color: theme.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'All cash flow',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: theme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                    color: theme.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: theme.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final CrossAxisAlignment align;
  final Color color;

  const _Stat({
    required this.label,
    required this.value,
    required this.align,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.nc;
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
            color: theme.textMuted,
          ),
        ),
        const SizedBox(height: 2),
        // Regular weight: the figure stands out by size and colour, not by being bold.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.3,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// The Expand affordance floating over the graph's top-right corner —
/// opens the fullscreen pan/zoom view. Styled as a small frosted-glass
/// chip (blurred, translucent background + hairline border) rather than a
/// plain icon so it stays legible sitting directly on top of the diagram's
/// ribbons/nodes, while remaining as visually light-touch as possible.
class _ExpandButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ExpandButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = context.nc;
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Material(
          color: theme.surface.withValues(alpha: 0.55),
          shape: CircleBorder(side: BorderSide(color: theme.border)),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                Icons.open_in_full_rounded,
                size: 14,
                color: theme.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Formats a Sankey tap's amount for display, e.g. in a snackbar or bottom
/// sheet header, using the flow's own currency.
String formatSankeyTapAmount(SankeyTapDetails details, String currencyCode) =>
    formatAmount(details.amount, currencyCode);
