import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/amanah.dart';
import '../../models/sadaqah_feed_item.dart';
import '../../providers/amanah_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/sadaqah_provider.dart';
import '../../services/amana_about_card_service.dart';
import '../../services/sadaqah_banner_service.dart';
import '../app_empty_state.dart';
import '../confirmation_sheet.dart';
import '../fetch_error.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import '../transaction_detail_sheet.dart';
import '../transaction_skeletons.dart';
import '../wallet_transaction_card.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Sub-tab enum (still public for deen_screen.dart)
// ─────────────────────────────────────────────────────────────────────────────

enum AmanaSubTab { debtsOwed, loansGiven, pledges }

// ─────────────────────────────────────────────────────────────────────────────
// Amana Tab (wired to real Riverpod state)
// ─────────────────────────────────────────────────────────────────────────────

class AmanaTab extends ConsumerWidget {
  final AmanaSubTab subTab;
  final ValueChanged<AmanaSubTab> onSubTabChanged;

  const AmanaTab({super.key, required this.subTab, required this.onSubTabChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(amanahProvider);
    final type = _tabToType(subTab);
    final records = state.byType(type);

    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(
          child: _AboutCard(
            title: 'About Amana',
            body:
                '"Fulfill all trusts." (Quran 4:58). Track your debts, loans given, and charitable pledges with honesty and clarity.',
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: _SubTabBar(
              tabs: const ['Debts Owed', 'Loans Given', 'Pledges'],
              selectedIndex: subTab.index,
              onTap: (i) => onSubTabChanged(AmanaSubTab.values[i]),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: _SectionHeader(
              subTab: subTab,
              onViewCompleted: () => _showCompletedSheet(context, subTab, type),
            ),
          ),
        ),
        if (state.isLoading)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, __) => const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: _AmanahCardSkeleton(),
                ),
                childCount: 3,
              ),
            ),
          )
        else if (state.error != null && records.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
              child: Center(
                child: FetchErrorState(
                  onRetry: () => ref.read(amanahProvider.notifier).fetch(),
                ),
              ),
            ),
          )
        else if (records.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
              child: Center(child: _EmptyState(subTab: subTab)),
            ),
          )
        else ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _AmanahCard(record: records[i]),
                ),
                childCount: records.length,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: _TotalRow(subTab: subTab, records: records),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ],
    );
  }

  AmanahType _tabToType(AmanaSubTab tab) {
    switch (tab) {
      case AmanaSubTab.debtsOwed:   return AmanahType.DEBT_OWED;
      case AmanaSubTab.loansGiven:  return AmanahType.LOAN_GIVEN;
      case AmanaSubTab.pledges:     return AmanahType.PLEDGE;
    }
  }

}

void showAmanahRecordSheet(
  BuildContext context, {
  AmanahRecord? record,
  required AmanahType type,
}) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Consumer(
      builder: (_, ref, __) => _RecordSheet(
        type: type,
        existing: record,
        onSave: (desc, amount, counterparty, dueDate, notes) async {
          if (record != null) {
            await ref.read(amanahProvider.notifier).update(
              record.id,
              description: desc,
              amount: amount,
              counterparty: counterparty,
              dueDate: dueDate,
              notes: notes,
            );
          } else {
            await ref.read(amanahProvider.notifier).create(
              type: type.name,
              description: desc,
              amount: amount,
              counterparty: counterparty,
              dueDate: dueDate,
              notes: notes,
            );
          }
        },
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Completed items sheet
// ─────────────────────────────────────────────────────────────────────────────

void _showCompletedSheet(BuildContext context, AmanaSubTab subTab, AmanahType type) {
  final titles = {
    AmanaSubTab.debtsOwed:  'Completed Debts',
    AmanaSubTab.loansGiven: 'Completed Loans',
    AmanaSubTab.pledges:    'Completed Pledges',
  };
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Consumer(
      builder: (_, ref, __) {
        final records = ref.watch(amanahProvider).completedByType(type);
        return _CompletedSheet(title: titles[subTab]!, records: records);
      },
    ),
  );
}

class _CompletedSheet extends StatelessWidget {
  final String title;
  final List<AmanahRecord> records;

  const _CompletedSheet({required this.title, required this.records});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: context.nc.muted,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.close_rounded, size: 18, color: context.nc.textMuted),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: records.isEmpty
                  ? Center(
                      child: Text(
                        'No completed items yet',
                        style: TextStyle(fontSize: 14, color: context.nc.textMuted),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.paddingOf(context).bottom + 24),
                      itemCount: records.length,
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _CompletedAmanahTile(record: records[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section header with Record button
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final AmanaSubTab subTab;
  final VoidCallback onViewCompleted;

  const _SectionHeader({
    required this.subTab,
    required this.onViewCompleted,
  });

  @override
  Widget build(BuildContext context) {
    final labels = {
      AmanaSubTab.debtsOwed:  ('Debts Owed', 'Money / items you owe to others'),
      AmanaSubTab.loansGiven: ('Loans Given', 'Money / items others owe you'),
      AmanaSubTab.pledges:    ('Pledges', "Charitable commitments you've made"),
    };
    final (title, subtitle) = labels[subTab]!;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Tooltip(
          message: 'View completed',
          child: GestureDetector(
            onTap: onViewCompleted,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.nc.muted,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_rounded, size: 19, color: context.nc.textSecondary),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Total row
// ─────────────────────────────────────────────────────────────────────────────

class _TotalRow extends StatelessWidget {
  final AmanaSubTab subTab;
  final List<AmanahRecord> records;

  const _TotalRow({required this.subTab, required this.records});

  @override
  Widget build(BuildContext context) {
    final total = records.fold<double>(0, (s, r) => s + (r.amount - r.paidAmount).clamp(0.0, double.maxFinite));
    String label;
    switch (subTab) {
      case AmanaSubTab.debtsOwed:   label = 'Total owed';
      case AmanaSubTab.loansGiven:  label = 'Total loaned out';
      case AmanaSubTab.pledges:     label = 'Total pledged';
    }

    final fmt = '\$${total.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+\.)'), (m) => '${m[1]},')}';
    final color = switch (subTab) {
      AmanaSubTab.debtsOwed  => NafiaColors.negative,
      AmanaSubTab.loansGiven => NafiaColors.brand,
      AmanaSubTab.pledges    => NafiaColors.gold,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 15, color: context.nc.textSecondary)),
          Text(
            fmt,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty state
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final AmanaSubTab subTab;
  const _EmptyState({required this.subTab});

  @override
  Widget build(BuildContext context) {
    final label = switch (subTab) {
      AmanaSubTab.debtsOwed  => 'No debts recorded yet',
      AmanaSubTab.loansGiven => 'No loans recorded yet',
      AmanaSubTab.pledges    => 'No pledges recorded yet',
    };
    return Text(
      label,
      style: TextStyle(fontSize: 15, color: context.nc.textMuted),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Amanah Card (unified for debt/loan/pledge)
// ─────────────────────────────────────────────────────────────────────────────

class _AmanahCard extends StatelessWidget {
  final AmanahRecord record;

  const _AmanahCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final accentColor = _cardAccentColor(record.type);
    final fmt = _fmtAmount(record.amount);

    return GestureDetector(
      onTap: () => _showAmanahActions(context, record),
      child: Container(
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(14),
          boxShadow: NafiaShadows.card,
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  record.description,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: context.nc.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                RichText(
                                  text: TextSpan(
                                    text: _counterpartyLabel(record.type),
                                    style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
                                    children: [
                                      TextSpan(
                                        text: record.counterparty,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: context.nc.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (record.dueDate != null || record.notes != null) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      if (record.dueDate != null)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.access_time_rounded, size: 13, color: context.nc.textMuted),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Due: ${record.dueDate}',
                                              style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                                            ),
                                          ],
                                        ),
                                      if (record.notes != null)
                                        Text(
                                          '"${record.notes}"',
                                          style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Amount: "remaining / total" when contributions exist, else just total
                          if (record.paidAmount > 0)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _fmtAmount(record.amount - record.paidAmount),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: accentColor,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                Text(
                                  '/ $fmt',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: context.nc.textMuted,
                                  ),
                                ),
                              ],
                            )
                          else
                            Text(
                              fmt,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                                letterSpacing: -0.3,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _ProgressBar(progress: record.progress, color: accentColor),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Completed Amanah tile — compact, minimal list treatment for the
// completed-items sheet (no progress bar, no "Paid" badge; the checkmark
// icon alone carries the completed state).
// ─────────────────────────────────────────────────────────────────────────────

class _CompletedAmanahTile extends StatelessWidget {
  final AmanahRecord record;

  const _CompletedAmanahTile({required this.record});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _showAmanahActions(context, record),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.nc.borderLight),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: context.nc.positiveSurface,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded, size: 16, color: NafiaColors.positive),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_counterpartyLabel(record.type)}${record.counterparty}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                  if (record.paidAt != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Completed ${DateFormat('MMM d, yyyy').format(DateTime.fromMillisecondsSinceEpoch(record.paidAt!))}',
                      style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _fmtAmount(record.amount),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: context.nc.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _showAmanahActions(BuildContext context, AmanahRecord record) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (modalCtx) => Consumer(
      builder: (_, ref, __) {
        return Container(
          decoration: BoxDecoration(
            color: modalCtx.nc.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(0, 0, 0, MediaQuery.viewPaddingOf(context).bottom + 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: modalCtx.nc.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: Icon(Icons.edit_outlined, color: context.nc.textPrimary),
                title: const Text('Edit'),
                onTap: () {
                  Navigator.of(modalCtx).pop();
                  showAmanahRecordSheet(context, record: record, type: record.type);
                },
              ),
              if (!record.isPaid) ...[
                ListTile(
                  leading: const Icon(Icons.payments_outlined, color: NafiaColors.brand),
                  title: const Text('Add Contribution'),
                  onTap: () {
                    final notifier = ref.read(amanahProvider.notifier);
                    Navigator.of(modalCtx).pop();
                    _showContributionSheet(context, record, notifier);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.check_circle_outline_rounded, color: NafiaColors.positive),
                  title: const Text('Mark as Complete'),
                  onTap: () {
                    final notifier = ref.read(amanahProvider.notifier);
                    Navigator.of(modalCtx).pop();
                    notifier.markPaid(record.id);
                  },
                ),
              ],
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: NafiaColors.negative),
                title: const Text('Delete', style: TextStyle(color: NafiaColors.negative)),
                onTap: () async {
                  final notifier = ref.read(amanahProvider.notifier);
                  Navigator.of(modalCtx).pop();
                  final confirmed = await showConfirmationSheet(
                    context,
                    title: 'Delete Record',
                    body: 'Are you sure you want to delete "${record.description}"?',
                    confirmLabel: 'Delete',
                    destructive: true,
                  );
                  if (confirmed == true) notifier.delete(record.id);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    ),
  );
}

Color _cardAccentColor(AmanahType type) {
  switch (type) {
    case AmanahType.DEBT_OWED:   return NafiaColors.negative;
    case AmanahType.LOAN_GIVEN:  return NafiaColors.positive;
    case AmanahType.PLEDGE:      return NafiaColors.warning;
  }
}

String _counterpartyLabel(AmanahType type) {
  switch (type) {
    case AmanahType.DEBT_OWED:   return 'Owed to: ';
    case AmanahType.LOAN_GIVEN:  return 'Owed by: ';
    case AmanahType.PLEDGE:      return 'For: ';
  }
}

String _fmtAmount(double v) =>
    '\$${v.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+\.)'), (m) => '${m[1]},')}';

void _showContributionSheet(BuildContext context, AmanahRecord record, AmanahNotifier notifier) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ContributionSheet(record: record, onSave: (amount) => notifier.contribute(record.id, amount)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Progress bar
// ─────────────────────────────────────────────────────────────────────────────

class _ProgressBar extends StatelessWidget {
  final double progress; // 0.0 – 1.0
  final Color color;

  const _ProgressBar({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    final pct = (progress * 100).round();
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 5,
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: context.nc.borderLight,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$pct%',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Contribution Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _ContributionSheet extends StatefulWidget {
  final AmanahRecord record;
  final Future<void> Function(double amount) onSave;

  const _ContributionSheet({required this.record, required this.onSave});

  @override
  State<_ContributionSheet> createState() => _ContributionSheetState();
}

class _ContributionSheetState extends State<_ContributionSheet> {
  final _amountCtrl = TextEditingController();
  bool _saving = false;
  bool _isValid = false;

  double get _remaining => widget.record.amount - widget.record.paidAmount;

  @override
  void initState() {
    super.initState();
    _amountCtrl.addListener(_checkValidity);
  }

  void _checkValidity() {
    final val = double.tryParse(_amountCtrl.text) ?? 0;
    final valid = val > 0 && val <= _remaining;
    if (valid != _isValid) setState(() => _isValid = valid);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final accentColor = _accentColorFor(widget.record.type);
    final fmt = _fmtAmount(widget.record.amount);
    final paidFmt = _fmtAmount(widget.record.paidAmount);
    final remainFmt = _fmtAmount(_remaining);

    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.record.description,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary, letterSpacing: -0.3),
            ),
            const SizedBox(height: 4),
            Text(
              '$paidFmt paid of $fmt',
              style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
            ),
            const SizedBox(height: 12),
            _ProgressBar(progress: widget.record.progress, color: accentColor),
            const SizedBox(height: 24),
            _fieldLabel(context, 'CONTRIBUTION AMOUNT (\$)'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
              autofocus: true,
              style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
              decoration: InputDecoration(
                hintText: 'Max $remainFmt remaining',
                hintStyle: TextStyle(color: context.nc.textMuted, fontSize: 15),
                filled: true,
                fillColor: context.nc.muted,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: (_saving || !_isValid) ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: accentColor.withValues(alpha: 0.35),
                  disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: _saving
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Save Contribution',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(double.parse(_amountCtrl.text));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  Color _accentColorFor(AmanahType type) {
    switch (type) {
      case AmanahType.DEBT_OWED:   return NafiaColors.negative;
      case AmanahType.LOAN_GIVEN:  return NafiaColors.brand;
      case AmanahType.PLEDGE:      return NafiaColors.gold;
    }
  }

  String _fmtAmount(double v) =>
      '\$${v.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+\.)'), (m) => '${m[1]},')}';
}

// ─────────────────────────────────────────────────────────────────────────────
// Record Sheet (create / edit)
// ─────────────────────────────────────────────────────────────────────────────

class _RecordSheet extends StatefulWidget {
  final AmanahType type;
  final AmanahRecord? existing;
  final Future<void> Function(
    String description,
    double amount,
    String counterparty,
    String? dueDate,
    String? notes,
  ) onSave;

  const _RecordSheet({required this.type, this.existing, required this.onSave});

  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _counterpartyCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  DateTime? _dueDate;
  bool _saving = false;
  bool _isValid = false;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    if (r != null) {
      _descCtrl.text = r.description;
      _amountCtrl.text = r.amount.toStringAsFixed(2);
      _counterpartyCtrl.text = r.counterparty;
      _notesCtrl.text = r.notes ?? '';
      if (r.dueDate != null) {
        _dueDate = DateTime.tryParse(r.dueDate!);
      }
    }
    _descCtrl.addListener(_checkValidity);
    _amountCtrl.addListener(_checkValidity);
    _counterpartyCtrl.addListener(_checkValidity);
    _checkValidity();
  }

  void _checkValidity() {
    final valid = _descCtrl.text.trim().isNotEmpty &&
        (double.tryParse(_amountCtrl.text) ?? 0) > 0 &&
        _counterpartyCtrl.text.trim().isNotEmpty;
    if (valid != _isValid) setState(() => _isValid = valid);
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _counterpartyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    final (title, subtitle, counterpartyLabel, descHint) = switch (widget.type) {
      AmanahType.DEBT_OWED  => ('Record a Debt Owed',  'Something you owe to someone',        'OWED TO (PERSON)',  'e.g. Borrowed for car repair'),
      AmanahType.LOAN_GIVEN => ('Record a Loan Given', 'Money you lent to someone',            'OWED BY (PERSON)',  'e.g. Lent for rent payment'),
      AmanahType.PLEDGE     => ('Record a Pledge',     'A charitable commitment you made',     'PLEDGED TO (CAUSE)', 'e.g. Donation to masjid renovation'),
    };

    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.nc.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _typeIcon(widget.type),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEdit ? 'Edit Record' : title,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: context.nc.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _fieldLabel(context, 'ITEM / DESCRIPTION'),
              const SizedBox(height: 6),
              _buildTextField(
                controller: _descCtrl,
                hint: descHint,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, 'AMOUNT (\$)'),
              const SizedBox(height: 6),
              _buildTextField(
                controller: _amountCtrl,
                hint: '0.00',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                validator: (v) {
                  final d = double.tryParse(v ?? '');
                  if (d == null || d <= 0) return 'Enter a valid amount > 0';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, counterpartyLabel),
              const SizedBox(height: 6),
              _buildTextField(
                controller: _counterpartyCtrl,
                hint: 'Name of the person',
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, 'AGREED PAYBACK DATE'),
              const SizedBox(height: 6),
              _DatePickerField(
                date: _dueDate,
                onChanged: (d) => setState(() => _dueDate = d),
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, 'NOTES (OPTIONAL)'),
              const SizedBox(height: 6),
              _buildTextField(
                controller: _notesCtrl,
                hint: 'Any additional details',
                maxLines: 2,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: (_saving || !_isValid) ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _typeColor(widget.type),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _typeColor(widget.type).withValues(alpha: 0.35),
                    disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Text(
                          isEdit ? 'Save Changes' : 'Save Record',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final dueDateStr = _dueDate != null
        ? '${_dueDate!.year.toString().padLeft(4, '0')}-'
            '${_dueDate!.month.toString().padLeft(2, '0')}-'
            '${_dueDate!.day.toString().padLeft(2, '0')}'
        : null;
    try {
      await widget.onSave(
        _descCtrl.text.trim(),
        double.parse(_amountCtrl.text),
        _counterpartyCtrl.text.trim(),
        dueDateStr,
        _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      maxLines: maxLines,
      style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: context.nc.textMuted, fontSize: 15),
        filled: true,
        fillColor: context.nc.muted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.negative, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.negative, width: 1.5),
        ),
      ),
    );
  }

  Widget _typeIcon(AmanahType type) {
    final (emoji, bg) = switch (type) {
      AmanahType.DEBT_OWED  => ('📥', const Color(0xFFFEE2E2)),
      AmanahType.LOAN_GIVEN => ('📤', const Color(0xFFDCFCE7)),
      AmanahType.PLEDGE     => ('🤲', const Color(0xFFFEF3C7)),
    };
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Center(child: Text(emoji, style: const TextStyle(fontSize: 24))),
    );
  }

  Color _typeColor(AmanahType type) {
    switch (type) {
      case AmanahType.DEBT_OWED:   return NafiaColors.negative;
      case AmanahType.LOAN_GIVEN:  return NafiaColors.brand;
      case AmanahType.PLEDGE:      return NafiaColors.gold;
    }
  }
}

Widget _fieldLabel(BuildContext context, String label) => Text(
  label,
  style: TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: context.nc.textMuted,
    letterSpacing: 0.8,
  ),
);

// ─────────────────────────────────────────────────────────────────────────────
// Date picker field
// ─────────────────────────────────────────────────────────────────────────────

class _DatePickerField extends StatelessWidget {
  final DateTime? date;
  final ValueChanged<DateTime?> onChanged;

  const _DatePickerField({required this.date, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final label = date != null
        ? '${date!.year.toString().padLeft(4, '0')}-'
            '${date!.month.toString().padLeft(2, '0')}-'
            '${date!.day.toString().padLeft(2, '0')}'
        : null;

    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date ?? DateTime.now(),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (picked != null) onChanged(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label ?? 'yyyy-mm-dd',
                style: TextStyle(
                  fontSize: 15,
                  color: label != null ? context.nc.textPrimary : context.nc.textMuted,
                ),
              ),
            ),
            if (date != null)
              GestureDetector(
                onTap: () => onChanged(null),
                child: Icon(Icons.close_rounded, size: 16, color: context.nc.textMuted),
              )
            else
              Icon(Icons.calendar_month_outlined, size: 16, color: context.nc.textMuted),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Amanah card skeleton
// ─────────────────────────────────────────────────────────────────────────────

class _AmanahCardSkeleton extends StatefulWidget {
  const _AmanahCardSkeleton();

  @override
  State<_AmanahCardSkeleton> createState() => _AmanahCardSkeletonState();
}

class _AmanahCardSkeletonState extends State<_AmanahCardSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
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
          child: Container(
            decoration: BoxDecoration(
              color: context.nc.surface,
              borderRadius: BorderRadius.circular(14),
              boxShadow: NafiaShadows.card,
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Container(
                    width: 4,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(14)),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _bar(height: 14, width: double.infinity),
                                const SizedBox(height: 8),
                                _bar(height: 11, width: 120),
                                const SizedBox(height: 8),
                                _bar(height: 10, width: 80),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          _bar(height: 14, width: 60),
                        ],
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

  Widget _bar({required double height, required double width}) => Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: context.nc.borderLight,
          borderRadius: BorderRadius.circular(6),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-tab bar
// ─────────────────────────────────────────────────────────────────────────────

class _SubTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const _SubTabBar({required this.tabs, required this.selectedIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(50),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = (constraints.maxWidth - 8) / tabs.length;
          final pillLeft = 4.0 + selectedIndex * pillWidth;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: pillLeft,
                top: 4,
                width: pillWidth,
                height: 32,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(Radius.circular(50)),
                    boxShadow: [
                      BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2)),
                    ],
                  ),
                ),
              ),
              Row(
                children: List.generate(tabs.length, (i) {
                  final isActive = selectedIndex == i;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => onTap(i),
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        height: 40,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 200),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              // Pill is always white so active text must always be dark
                              color: isActive ? NafiaColors.textPrimary : context.nc.textSecondary,
                            ),
                            child: Text(tabs[i]),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// About card
// ─────────────────────────────────────────────────────────────────────────────

class _AboutCard extends StatefulWidget {
  final String title;
  final String body;
  const _AboutCard({required this.title, required this.body});

  @override
  State<_AboutCard> createState() => _AboutCardState();
}

class _AboutCardState extends State<_AboutCard> with SingleTickerProviderStateMixin {
  late final AnimationController _dismissController;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  bool _checked = false;
  bool _dismissed = false;
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    _dismissController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _opacity = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(parent: _dismissController, curve: Curves.easeIn),
    );
    _slide = Tween<Offset>(begin: Offset.zero, end: const Offset(0, -0.12)).animate(
      CurvedAnimation(parent: _dismissController, curve: Curves.easeIn),
    );
    _load();
  }

  Future<void> _load() async {
    final dismissed = await AmanaAboutCardService.isDismissed();
    if (!mounted) return;
    setState(() {
      _dismissed = dismissed;
      _checked = true;
    });
  }

  Future<void> _dismiss() async {
    await _dismissController.forward();
    if (!mounted) return;
    // Collapse only after the fade/slide finishes, so the card shrinks away
    // rather than the content visibly squashing while still visible.
    setState(() => _collapsed = true);
    await AmanaAboutCardService.markDismissed();
  }

  @override
  void dispose() {
    _dismissController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked || _dismissed) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: _collapsed
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: FadeTransition(
                opacity: _opacity,
                child: SlideTransition(
                  position: _slide,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      // warningSurface is a Figma-locked pastel meant for small
                      // badges that stay bright even in dark mode — fine for a
                      // pill, but a full-bleed card in that same bright cream
                      // reads as a UI bug against the dark navy background. Use
                      // a proper dark-adaptive amber wash here instead.
                      color: isDark
                          ? Color.alphaBlend(
                              const Color(0xFFC4962A).withValues(alpha: 0.14),
                              context.nc.surface,
                            )
                          : context.nc.warningSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFFC4962A).withValues(alpha: 0.35)
                            : const Color(0xFFFDE68A),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: Color(0xFFD97706),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.body,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: context.nc.textSecondary,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 32,
                          height: 32,
                          child: IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: Color(0xFFD97706),
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: _dismiss,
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

// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// Sadaqah tab content (redirect)
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// Sadaqah tab — full implementation
// ─────────────────────────────────────────────────────────────────────────────

class SadaqahTabContent extends ConsumerStatefulWidget {
  const SadaqahTabContent({super.key});

  @override
  ConsumerState<SadaqahTabContent> createState() => _SadaqahTabContentState();
}

class _SadaqahTabContentState extends ConsumerState<SadaqahTabContent> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(sadaqahProvider.notifier).fetch());
  }

  @override
  Widget build(BuildContext context) {
    return const _SadaqahSummaryTab();
  }
}

// ── Summary sub-tab ───────────────────────────────────────────────────────────

class _SadaqahSummaryTab extends ConsumerWidget {
  const _SadaqahSummaryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sadaqahProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(sadaqahProvider.notifier).fetch(),
      child: NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollEndNotification && n.metrics.extentAfter < 200) {
          ref.read(sadaqahProvider.notifier).loadMore();
        }
        return false;
      },
      child: CustomScrollView(
        slivers: [
          // ── Period filter chips ──────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: SadaqahPeriod.values.map((p) {
                    final isActive = state.period == p;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => ref.read(sadaqahProvider.notifier).setPeriod(p),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: isActive ? NafiaColors.brand : context.nc.surface,
                            borderRadius: BorderRadius.circular(50),
                            border: Border.all(
                              color: isActive ? NafiaColors.brand : context.nc.border,
                            ),
                          ),
                          child: Text(
                            p.label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isActive ? Colors.white : context.nc.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),

          // ── Your Sadaqah card ─────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: _SadaqahTotalCard(
                total: state.total ?? 0,
                isLoading: state.isLoadingTotal && state.total == null,
              ),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 20)),

          // ── Donations list ────────────────────────────────────────────────
          if (state.isLoadingItems && state.items.isEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, __) => const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: TransactionSkeleton(),
                  ),
                  childCount: 5,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ] else if (state.error != null && state.items.isEmpty) ...[
            // SliverFillRemaining must be the last sliver — no spacer after it.
            NavAwareEmptyState(
              child: FetchErrorState(
                onRetry: () => ref.read(sadaqahProvider.notifier).fetch(),
              ),
            ),
          ] else if (state.items.isEmpty) ...[
            // SliverFillRemaining must be the last sliver — no spacer after it.
            const NavAwareEmptyState(child: _SadaqahEmptyList()),
          ] else ...[
            const SliverToBoxAdapter(child: _SadaqahFeedExplainerBanner()),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final item = state.items[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _SadaqahFeedItemCard(
                        item: item,
                        onTap: () => item.source == SadaqahSource.flagged
                            ? showTransactionDetail(context, item.toTransactionSeed())
                            : showSadaqahDonationDetail(context, item),
                      ),
                    );
                  },
                  childCount: state.items.length,
                ),
              ),
            ),
            if (state.isLoadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ],
      ),
    ));
  }
}

// ── Explainer banner (shown once, dismissible, never shown again) ─────────────

/// Explains what shows up in the Sadaqah feed the first time the user has
/// anything in it. Dismissing it (the X) persists via [SadaqahBannerService]
/// so it never shows again on this device.
class _SadaqahFeedExplainerBanner extends StatefulWidget {
  const _SadaqahFeedExplainerBanner();

  @override
  State<_SadaqahFeedExplainerBanner> createState() => _SadaqahFeedExplainerBannerState();
}

class _SadaqahFeedExplainerBannerState extends State<_SadaqahFeedExplainerBanner> {
  bool _dismissedLocally = false;
  bool _checked = false;
  bool _alreadyDismissed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final dismissed = await SadaqahBannerService.isDismissed();
    if (!mounted) return;
    setState(() {
      _alreadyDismissed = dismissed;
      _checked = true;
    });
  }

  Future<void> _dismiss() async {
    setState(() => _dismissedLocally = true);
    await SadaqahBannerService.markDismissed();
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked || _dismissedLocally || _alreadyDismissed) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: NafiaShadows.card,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: NafiaColors.brand.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.info_outline_rounded, color: NafiaColors.brand, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'What shows up here',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Donations you make, recurring gifts, round-ups, and any transaction you flag as sadaqah — all in one place.',
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted, height: 1.4),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 32,
              height: 32,
              child: IconButton(
                icon: Icon(Icons.close_rounded, size: 16, color: context.nc.textMuted),
                padding: EdgeInsets.zero,
                onPressed: _dismiss,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Unified feed row: donation (manual/recurring/round-up) or flagged tx ──────

class _SadaqahSourceMeta {
  final IconData icon;
  final Color color;
  final String label;
  const _SadaqahSourceMeta(this.icon, this.color, this.label);
}

const Map<SadaqahSource, _SadaqahSourceMeta> _sadaqahSourceMeta = {
  SadaqahSource.manual: _SadaqahSourceMeta(
      Icons.volunteer_activism_outlined, NafiaColors.brand, 'Donation'),
  SadaqahSource.recurring: _SadaqahSourceMeta(
      Icons.volunteer_activism_outlined, NafiaColors.brand, 'Recurring donation'),
  SadaqahSource.roundUp: _SadaqahSourceMeta(
      Icons.currency_exchange_rounded, NafiaColors.gold, 'Round-up'),
};

class _SadaqahFeedItemCard extends ConsumerWidget {
  final SadaqahFeedItem item;
  final VoidCallback onTap;

  const _SadaqahFeedItemCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateLabel = DateFormat('MMM d, yyyy').format(item.date);

    final IconData icon;
    final Color color;
    final String subtitle;
    final String? iconUrl;

    if (item.source == SadaqahSource.flagged) {
      final names = ref.watch(categoryNamesProvider);
      final category = names[item.category ?? ''] ?? (item.category ?? '');
      icon = WalletTransactionCard.categoryIcon(category);
      color = WalletTransactionCard.categoryColor(category);
      subtitle = dateLabel;
      iconUrl = item.categoryIconUrl;
    } else {
      final meta = _sadaqahSourceMeta[item.source]!;
      icon = meta.icon;
      color = meta.color;
      subtitle = '$dateLabel · ${meta.label}';
      iconUrl = null;
    }

    // No leading "-" here, unlike WalletTransactionCard's expense rows — a
    // sadaqah entry is framed as good given (khair), not money lost.
    final amountDisplay =
        NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(item.amount);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: NafiaShadows.card,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: iconUrl != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: CachedNetworkImage(
                        imageUrl: iconUrl,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) =>
                            Icon(icon, color: color, size: 18),
                      ),
                    )
                  : Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: context.nc.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              amountDisplay,
              style: GoogleFonts.dmMono(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Donation detail sheet (read-only — manual/recurring/round-up entries) ─────

void showSadaqahDonationDetail(BuildContext context, SadaqahFeedItem item) {
  final meta = _sadaqahSourceMeta[item.source]!;
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: meta.color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(meta.icon, color: meta.color, size: 26),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(item.amount),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                item.title,
                style: TextStyle(fontSize: 15, color: context.nc.textSecondary),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            _SadaqahDetailRow(label: 'Type', value: meta.label),
            _SadaqahDetailRow(label: 'Date', value: DateFormat('MMM d, yyyy').format(item.date)),
          ],
        ),
      ),
    ),
  );
}

class _SadaqahDetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _SadaqahDetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: context.nc.textMuted)),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sadaqah menu sheet (opened from the Deen screen's "+" button) ─────────────

void showSadaqahMenuSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => const _SadaqahMenuSheet(),
  );
}

class _SadaqahMenuSheet extends StatelessWidget {
  const _SadaqahMenuSheet();

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: context.nc.brandLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: Text('🕌', style: TextStyle(fontSize: 24)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sadaqah',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      'Choose how you\'d like to give',
                      style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _SadaqahMenuRow(
            icon: Icons.mosque_rounded,
            iconBg: context.nc.brandLight,
            iconColor: NafiaColors.brand,
            title: 'Make a Donation',
            subtitle: 'Give to a verified masjid or org',
            onTap: () {
              Navigator.of(context).pop();
              context.push('/donate/masjid');
            },
          ),
          Divider(height: 1, color: context.nc.borderLight),
          _SadaqahMenuRow(
            icon: Icons.currency_exchange_rounded,
            iconBg: context.nc.goldLight,
            iconColor: NafiaColors.gold,
            title: 'Configure Round-Ups',
            subtitle: 'Donate spare change automatically',
            onTap: () {
              Navigator.of(context).pop();
              context.push('/insights/round-ups');
            },
          ),
        ],
      ),
    );
  }
}

class _SadaqahMenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SadaqahMenuRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Total card ────────────────────────────────────────────────────────────────

class _SadaqahTotalCard extends StatefulWidget {
  final double total;
  final bool isLoading;

  const _SadaqahTotalCard({required this.total, required this.isLoading});

  static const _hadith =
      '"The best charity is that given when you are in need." — Prophet ﷺ';

  @override
  State<_SadaqahTotalCard> createState() => _SadaqahTotalCardState();
}

class _SadaqahTotalCardState extends State<_SadaqahTotalCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _opacity = Tween<double>(begin: 0.25, end: 0.55).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
    if (widget.isLoading) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_SadaqahTotalCard old) {
    super.didUpdateWidget(old);
    if (widget.isLoading && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.isLoading && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final formatted =
        NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(widget.total);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: NafiaColors.brand,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your Sadaqah',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 6),
          if (widget.isLoading)
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: _opacity,
                builder: (_, __) => Opacity(
                  opacity: _opacity.value,
                  child: Container(
                    width: 180,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            )
          else
            Text(
              formatted,
              style: GoogleFonts.fraunces(
                fontSize: 36,
                fontWeight: FontWeight.w300,
                color: Colors.white,
                letterSpacing: -0.5,
              ),
            ),
          const SizedBox(height: 12),
          Text(
            _SadaqahTotalCard._hadith,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.75),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Empty state for donations list ────────────────────────────────────────────

class _SadaqahEmptyList extends StatelessWidget {
  const _SadaqahEmptyList();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No sadaqah yet.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Give a little. The akhira returns are unmatched.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.nc.textMuted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Zakat tab content (redirect)
// ─────────────────────────────────────────────────────────────────────────────

class ZakatTabContent extends StatelessWidget {
  final VoidCallback onNavigate;
  const ZakatTabContent({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AppEmptyState(
        icon: Icons.star_rounded,
        accentColor: const Color(0xFFD97706),
        title: 'Zakat',
        message: 'Calculate your annual Zakat based on your nisab, give to verified causes, and track your obligations.',
        buttonLabel: 'Open Zakat',
        onButtonTap: onNavigate,
      ),
    );
  }
}
