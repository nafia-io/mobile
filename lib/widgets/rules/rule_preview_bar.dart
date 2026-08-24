import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/rule.dart';
import '../../services/api_service.dart';

/// Live "Matches N transactions" strip pinned above the rule editor's Save
/// button. Debounced 400ms after the condition stops changing; shimmer
/// while loading, never a spinner. Shows a horizontally scrollable strip of
/// up to 3 sample rows so the user can sanity-check *which* transactions
/// matched, not just how many.
class RulePreviewBar extends StatefulWidget {
  final RuleCondition condition;

  const RulePreviewBar({super.key, required this.condition});

  @override
  State<RulePreviewBar> createState() => _RulePreviewBarState();
}

class _RulePreviewBarState extends State<RulePreviewBar> {
  Timer? _debounce;
  RulePreview? _result;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant RulePreviewBar old) {
    super.didUpdateWidget(old);
    if (_conditionKey(old.condition) != _conditionKey(widget.condition)) {
      _schedule();
    }
  }

  String _conditionKey(RuleCondition c) => c.conditions.map((l) => '${l.field.wire}${l.op.wire}${l.value}${l.values}${l.min}${l.max}').join('|');

  void _schedule() {
    _debounce?.cancel();
    if (widget.condition.conditions.every((c) => !c.isComplete)) {
      setState(() { _result = null; _loading = false; });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 400), _fetch);
  }

  Future<void> _fetch() async {
    final complete = widget.condition.conditions.where((c) => c.isComplete).toList();
    if (complete.isEmpty) {
      if (mounted) setState(() { _result = null; _loading = false; });
      return;
    }
    try {
      final result = await ApiService.previewRule(RuleCondition(match: widget.condition.match, conditions: complete));
      if (mounted) setState(() { _result = result; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _result = null; _loading = false; });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_loading)
            _Shimmer(width: 140)
          else if (result == null)
            Text('Add a condition to preview matches', style: TextStyle(fontSize: 13, color: context.nc.textMuted))
          else
            Text(
              '${result.approximate ? '~' : ''}${result.matchCount} transaction${result.matchCount == 1 ? '' : 's'} match'
              '${result.approximate ? ' (last 24 months)' : ''}',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
            ),
          if (result != null && result.sample.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: result.sample.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) => _SampleChip(title: result.sample[i].title, amount: result.sample[i].displayAmount),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SampleChip extends StatelessWidget {
  final String title;
  final double amount;

  const _SampleChip({required this.title, required this.amount});

  static final _currency = NumberFormat.currency(symbol: r'$', decimalDigits: 2);

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 160),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.nc.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.nc.textPrimary), overflow: TextOverflow.ellipsis),
          Text(_currency.format(amount), style: TextStyle(fontSize: 11, color: context.nc.textSecondary)),
        ],
      ),
    );
  }
}

class _Shimmer extends StatefulWidget {
  final double width;
  const _Shimmer({required this.width});

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Container(width: widget.width, height: 16, decoration: BoxDecoration(color: context.nc.border, borderRadius: BorderRadius.circular(6))),
        ),
      ),
    );
  }
}
