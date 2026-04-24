import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/roundups.dart';
import '../providers/roundups_provider.dart';

class RoundUpsScreen extends ConsumerStatefulWidget {
  const RoundUpsScreen({super.key});

  @override
  ConsumerState<RoundUpsScreen> createState() => _RoundUpsScreenState();
}

class _RoundUpsScreenState extends ConsumerState<RoundUpsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(roundUpsProvider.notifier).fetchOverview());
  }

  Future<void> _openSetupModal() async {
    final state = ref.read(roundUpsProvider);
    final overview = state.overview;
    final result = await showModalBottomSheet<_RoundUpsSetupDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: NafiaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _RoundUpsSetupSheet(
        accounts: state.connectedAccounts,
        initialSelectedIds:
            overview?.selectedAccounts.map((a) => a.accountId).toSet() ?? {},
        initialInterval: overview?.schedule?.interval ?? 'weekly',
        initialWeeklyDay: overview?.schedule?.weeklyDay ?? 1,
      ),
    );

    if (result == null || !mounted) return;

    final success = await ref
        .read(roundUpsProvider.notifier)
        .saveSetup(
          accountIds: result.selectedAccountIds,
          interval: result.interval,
          weeklyDay: result.interval == 'weekly' ? result.weeklyDay : null,
          monthlyTiming: result.interval == 'monthly' ? 'end' : null,
        );

    if (!mounted) return;
    final error = ref.read(roundUpsProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Round ups have been updated.'
              : (error ?? 'Failed to save round ups setup.'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roundUpsProvider);
    final overview = state.overview;

    return Scaffold(
      backgroundColor: NafiaColors.scaffold,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          color: NafiaColors.textPrimary,
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Round Ups',
          style: TextStyle(
            color: NafiaColors.textPrimary,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: state.isLoading && overview == null
          ? const Center(
              child: CircularProgressIndicator(color: NafiaColors.brand),
            )
          : RefreshIndicator(
              color: NafiaColors.brand,
              onRefresh: () =>
                  ref.read(roundUpsProvider.notifier).fetchOverview(),
              child: (overview == null || !overview.hasSetup)
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      children: [
                        _RoundUpsEmptyState(onSetupTap: _openSetupModal),
                      ],
                    )
                  : _RoundUpsLoadedView(
                      overview: overview,
                      onEditSetupTap: _openSetupModal,
                    ),
            ),
    );
  }
}

class _RoundUpsLoadedView extends StatelessWidget {
  final RoundUpsOverview overview;
  final VoidCallback onEditSetupTap;

  const _RoundUpsLoadedView({
    required this.overview,
    required this.onEditSetupTap,
  });

  String _formatNextCharge(DateTime? date) {
    if (date == null) return 'Not scheduled';
    return DateFormat('MMM d').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = overview.selectedAccounts.length;
    final history = overview.history;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF059669), Color(0xFF0D9488)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Round Ups',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Track spare change accumulated from selected accounts and settle it on your chosen schedule.',
                style: TextStyle(color: Colors.white70, height: 1.4),
              ),
              const SizedBox(height: 10),
              Text(
                overview.schedule?.label ?? 'Schedule not set',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                label: 'Accumulated',
                value: overview.accumulatedLabel,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricCard(
                label: 'Next charge',
                value: _formatNextCharge(overview.nextChargeDate),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onEditSetupTap,
          child: _MetricCard(
            label: 'Selected accounts',
            value: selectedCount == 1
                ? '1 linked account'
                : '$selectedCount linked accounts',
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: NafiaColors.textMuted,
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'History',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: NafiaColors.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        if (history.isEmpty)
          const _RoundUpsEmptyHistory()
        else
          _GroupedRoundUpsHistoryList(entries: history),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final Widget? trailing;

  const _MetricCard({required this.label, required this.value, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: NafiaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: NafiaColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: NafiaColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundUpsEmptyState extends StatelessWidget {
  final VoidCallback onSetupTap;

  const _RoundUpsEmptyState({required this.onSetupTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: NafiaColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: const Color(0xFFD1FAE5),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.currency_exchange_rounded,
              color: Color(0xFF047857),
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Set up Round Ups',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Select the accounts you want to track and choose when your accumulated round ups should be charged.',
            style: TextStyle(
              fontSize: 14,
              color: NafiaColors.textMuted,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: NafiaGradients.brand,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: onSetupTap,
                  child: const Center(
                    child: Text(
                      'Set Up Round Ups',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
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

class _RoundUpsEmptyHistory extends StatelessWidget {
  const _RoundUpsEmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NafiaColors.border),
      ),
      child: const Text(
        'Once tracked purchases appear, round-up history will show here.',
        style: TextStyle(color: NafiaColors.textMuted),
      ),
    );
  }
}

class _GroupedRoundUpsHistoryList extends StatelessWidget {
  final List<RoundUpsHistoryEntry> entries;

  const _GroupedRoundUpsHistoryList({required this.entries});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final grouped = <Object>[];
    DateTime? lastDay;
    for (final entry in entries) {
      final date = entry.occurredAtDate;
      final day = DateTime(date.year, date.month, date.day);
      if (lastDay == null || day != lastDay) {
        grouped.add(day);
        lastDay = day;
      }
      grouped.add(entry);
    }

    return ListView.builder(
      itemCount: grouped.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) {
        final item = grouped[index];
        if (item is DateTime) {
          final label = item == today
              ? 'Today'
              : item == yesterday
              ? 'Yesterday'
              : DateFormat('MMMM d').format(item);
          return Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textMuted,
              ),
            ),
          );
        }

        final entry = item as RoundUpsHistoryEntry;
        final previous = index > 0 ? grouped[index - 1] : null;
        final next = index < grouped.length - 1 ? grouped[index + 1] : null;
        final isFirst = previous is DateTime;
        final isLast = next == null || next is DateTime;

        return Container(
          decoration: BoxDecoration(
            color: NafiaColors.surface,
            borderRadius: BorderRadius.vertical(
              top: isFirst ? const Radius.circular(16) : Radius.zero,
              bottom: isLast ? const Radius.circular(16) : Radius.zero,
            ),
            boxShadow: isFirst ? NafiaShadows.card : null,
          ),
          child: Column(
            children: [
              _RoundUpHistoryTile(entry: entry),
              if (!isLast)
                const Divider(
                  height: 1,
                  indent: 68,
                  color: NafiaColors.borderLight,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RoundUpHistoryTile extends StatelessWidget {
  final RoundUpsHistoryEntry entry;

  const _RoundUpHistoryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFD1FAE5),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.currency_exchange_rounded,
              color: Color(0xFF047857),
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.merchant,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      '${entry.spentLabel} purchase',
                      style: const TextStyle(
                        fontSize: 11,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: NafiaColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        entry.accountName,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: NafiaColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Text(
            '+${entry.roundUpLabel}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: Color(0xFF047857),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundUpsSetupSheet extends StatefulWidget {
  final List<RoundUpsConnectedAccount> accounts;
  final Set<String> initialSelectedIds;
  final String initialInterval;
  final int initialWeeklyDay;

  const _RoundUpsSetupSheet({
    required this.accounts,
    required this.initialSelectedIds,
    required this.initialInterval,
    required this.initialWeeklyDay,
  });

  @override
  State<_RoundUpsSetupSheet> createState() => _RoundUpsSetupSheetState();
}

class _RoundUpsSetupSheetState extends State<_RoundUpsSetupSheet> {
  late Set<String> _selectedIds;
  late String _interval;
  late int _weeklyDay;

  @override
  void initState() {
    super.initState();
    _selectedIds = {...widget.initialSelectedIds};
    _interval = widget.initialInterval;
    _weeklyDay = widget.initialWeeklyDay;
  }

  @override
  Widget build(BuildContext context) {
    final hasAccounts = widget.accounts.isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(
            child: SizedBox(
              width: 36,
              child: Divider(thickness: 4, color: NafiaColors.border),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Round Ups setup',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Choose accounts and charge schedule.',
            style: TextStyle(color: NafiaColors.textMuted),
          ),
          const SizedBox(height: 16),
          const Text('Accounts', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (!hasAccounts)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(
                'No connected accounts yet. Link a bank account first.',
                style: TextStyle(color: NafiaColors.textMuted),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.accounts.length,
                itemBuilder: (context, index) {
                  final account = widget.accounts[index];
                  final selected = _selectedIds.contains(account.accountId);
                  return CheckboxListTile(
                    value: selected,
                    onChanged: (value) {
                      setState(() {
                        if (value == true) {
                          _selectedIds.add(account.accountId);
                        } else {
                          _selectedIds.remove(account.accountId);
                        }
                      });
                    },
                    title: Text(account.name),
                    subtitle: Text(
                      account.mask == null
                          ? account.type
                          : '•••• ${account.mask}',
                    ),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                  );
                },
              ),
            ),
          const SizedBox(height: 12),
          const Text('Schedule', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'weekly', label: Text('Weekly')),
              ButtonSegment(value: 'monthly', label: Text('End of month')),
            ],
            selected: {_interval},
            onSelectionChanged: (selection) {
              setState(() => _interval = selection.first);
            },
          ),
          if (_interval == 'weekly') ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _weeklyDay,
              decoration: const InputDecoration(labelText: 'Charge day'),
              items: const [
                DropdownMenuItem(value: 1, child: Text('Monday')),
                DropdownMenuItem(value: 2, child: Text('Tuesday')),
                DropdownMenuItem(value: 3, child: Text('Wednesday')),
                DropdownMenuItem(value: 4, child: Text('Thursday')),
                DropdownMenuItem(value: 5, child: Text('Friday')),
                DropdownMenuItem(value: 6, child: Text('Saturday')),
                DropdownMenuItem(value: 7, child: Text('Sunday')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _weeklyDay = value);
              },
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: !hasAccounts || _selectedIds.isEmpty
                  ? null
                  : () {
                      Navigator.of(context).pop(
                        _RoundUpsSetupDraft(
                          selectedAccountIds: _selectedIds.toList(),
                          interval: _interval,
                          weeklyDay: _weeklyDay,
                        ),
                      );
                    },
              child: const Text('Save setup'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundUpsSetupDraft {
  final List<String> selectedAccountIds;
  final String interval;
  final int weeklyDay;

  const _RoundUpsSetupDraft({
    required this.selectedAccountIds,
    required this.interval,
    required this.weeklyDay,
  });
}
