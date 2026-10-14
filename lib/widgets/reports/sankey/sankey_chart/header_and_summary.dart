part of '../sankey_chart.dart';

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
