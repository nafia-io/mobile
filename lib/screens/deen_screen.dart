import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../widgets/islamic_header_background.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Fake data models
// ─────────────────────────────────────────────────────────────────────────────

enum _AmanaSubTab { debtsOwed, loansGiven, pledges }

class _DebtEntry {
  final String title;
  final String counterparty;
  final double amount;
  final String? dueDate;
  final String? notes;

  const _DebtEntry({
    required this.title,
    required this.counterparty,
    required this.amount,
    this.dueDate,
    this.notes,
  });
}

class _LoanEntry {
  final String title;
  final String counterparty;
  final double amount;
  final String? dueDate;
  final String? notes;

  const _LoanEntry({
    required this.title,
    required this.counterparty,
    required this.amount,
    this.dueDate,
    this.notes,
  });
}

class _PledgeEntry {
  final String title;
  final String cause;
  final double amount;
  final String? dueDate;
  final bool fulfilled;

  const _PledgeEntry({
    required this.title,
    required this.cause,
    required this.amount,
    this.dueDate,
    this.fulfilled = false,
  });
}

const _fakeDebts = [
  _DebtEntry(
    title: 'Personal loan',
    counterparty: 'Uncle Ahmad',
    amount: 2500.00,
    dueDate: 'Jun 2024',
    notes: 'Monthly installments',
  ),
  _DebtEntry(
    title: 'Car repair help',
    counterparty: 'Bilal Hassan',
    amount: 300.00,
    dueDate: 'Apr 2024',
  ),
];

const _fakeLoans = [
  _LoanEntry(
    title: 'Emergency loan',
    counterparty: 'Omar Khalid',
    amount: 500.00,
    dueDate: 'Aug 2024',
    notes: 'For medical expenses',
  ),
  _LoanEntry(
    title: 'Business support',
    counterparty: 'Sara Mahmoud',
    amount: 1200.00,
    dueDate: 'Dec 2024',
  ),
];

const _fakePledges = [
  _PledgeEntry(
    title: 'Masjid renovation',
    cause: 'Al-Noor Mosque',
    amount: 200.00,
    dueDate: 'Ramadan 2024',
    fulfilled: false,
  ),
  _PledgeEntry(
    title: 'Orphan sponsorship',
    cause: 'Islamic Relief',
    amount: 150.00,
    dueDate: 'Monthly',
    fulfilled: true,
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// Deen Screen
// ─────────────────────────────────────────────────────────────────────────────

enum _DeenTab { amana, sadaqah, zakat }

class DeenScreen extends StatefulWidget {
  const DeenScreen({super.key});

  @override
  State<DeenScreen> createState() => _DeenScreenState();
}

class _DeenScreenState extends State<DeenScreen> {
  _DeenTab _activeTab = _DeenTab.amana;
  _AmanaSubTab _amanaSubTab = _AmanaSubTab.debtsOwed;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIslamicHeaderScaffoldBg,
      body: Column(
        children: [
          // ── Header ──────────────────────────────────────────────────────────
          IslamicHeaderBackground(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'بِسْمِ اللهِ الرَّحْمَٰنِ الرَّحِيمِ',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFFAEC6E8),
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Deen Tools',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Top tab pills
                    _TabPills(
                      tabs: const ['Amana', 'Sadaqah', 'Zakat'],
                      selectedIndex: _activeTab.index,
                      onTap: (i) => setState(() => _activeTab = _DeenTab.values[i]),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // ── Content ─────────────────────────────────────────────────────────
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xFFF4F5FA),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: _buildTabContent(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabContent(BuildContext context) {
    switch (_activeTab) {
      case _DeenTab.amana:
        return _AmanaTab(
          subTab: _amanaSubTab,
          onSubTabChanged: (t) => setState(() => _amanaSubTab = t),
        );
      case _DeenTab.sadaqah:
        return _SadaqahTabContent(onNavigate: () => context.push('/insights/sadaqah'));
      case _DeenTab.zakat:
        return _ZakatTabContent(onNavigate: () => context.push('/insights/zakat'));
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab pills widget
// ─────────────────────────────────────────────────────────────────────────────

class _TabPills extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const _TabPills({
    required this.tabs,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final selected = i == selectedIndex;
          return Expanded(
            child: GestureDetector(
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeInOut,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  tabs[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: selected ? NafiaColors.brand : const Color(0xFFAEC6E8),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Amana Tab
// ─────────────────────────────────────────────────────────────────────────────

class _AmanaTab extends StatelessWidget {
  final _AmanaSubTab subTab;
  final ValueChanged<_AmanaSubTab> onSubTabChanged;

  const _AmanaTab({required this.subTab, required this.onSubTabChanged});

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        // About card
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: _AboutCard(
              title: 'About Amana',
              body:
                  '"Fulfill all trusts." (Quran 4:58). Track your debts, loans given, and charitable pledges with honesty and clarity.',
            ),
          ),
        ),
        // Sub-tab bar
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: _SubTabBar(
              tabs: const ['Debts Owed', 'Loans Given', 'Pledges'],
              selectedIndex: subTab.index,
              onTap: (i) => onSubTabChanged(_AmanaSubTab.values[i]),
            ),
          ),
        ),
        // Section header
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: _SectionHeader(subTab: subTab),
          ),
        ),
        // List
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          sliver: _buildList(subTab),
        ),
        // Total row
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _TotalRow(subTab: subTab),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ],
    );
  }

  Widget _buildList(_AmanaSubTab tab) {
    switch (tab) {
      case _AmanaSubTab.debtsOwed:
        return SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _DebtCard(debt: _fakeDebts[i]),
            ),
            childCount: _fakeDebts.length,
          ),
        );
      case _AmanaSubTab.loansGiven:
        return SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _LoanCard(loan: _fakeLoans[i]),
            ),
            childCount: _fakeLoans.length,
          ),
        );
      case _AmanaSubTab.pledges:
        return SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PledgeCard(pledge: _fakePledges[i]),
            ),
            childCount: _fakePledges.length,
          ),
        );
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final _AmanaSubTab subTab;
  const _SectionHeader({required this.subTab});

  @override
  Widget build(BuildContext context) {
    final labels = {
      _AmanaSubTab.debtsOwed: ('Debts Owed', 'Money / items you owe to others'),
      _AmanaSubTab.loansGiven: ('Loans Given', 'Money / items others owe you'),
      _AmanaSubTab.pledges: ('Pledges', 'Charitable commitments you\'ve made'),
    };
    final (title, subtitle) = labels[subTab]!;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: NafiaColors.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: NafiaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        _RecordButton(onTap: () {}),
      ],
    );
  }
}

class _TotalRow extends StatelessWidget {
  final _AmanaSubTab subTab;
  const _TotalRow({required this.subTab});

  @override
  Widget build(BuildContext context) {
    double total;
    String label;
    switch (subTab) {
      case _AmanaSubTab.debtsOwed:
        total = _fakeDebts.fold(0, (s, d) => s + d.amount);
        label = 'Total owed';
      case _AmanaSubTab.loansGiven:
        total = _fakeLoans.fold(0, (s, l) => s + l.amount);
        label = 'Total loaned out';
      case _AmanaSubTab.pledges:
        total = _fakePledges.fold(0, (s, p) => s + p.amount);
        label = 'Total pledged';
    }

    final fmt = '\$${total.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+\.)'), (m) => '${m[1]},')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 15,
              color: NafiaColors.textSecondary,
            ),
          ),
          Text(
            fmt,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: NafiaColors.negative,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-tab bar
// ─────────────────────────────────────────────────────────────────────────────

class _SubTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const _SubTabBar({
    required this.tabs,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE8EAF2),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final selected = i == selectedIndex;
          return Expanded(
            child: GestureDetector(
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeInOut,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: selected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(50),
                  boxShadow: selected
                      ? [
                          const BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  tabs[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? NafiaColors.textPrimary
                        : NafiaColors.textMuted,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// About card
// ─────────────────────────────────────────────────────────────────────────────

class _AboutCard extends StatelessWidget {
  final String title;
  final String body;
  const _AboutCard({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFFD97706)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFD97706),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 13,
                    color: NafiaColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Record button
// ─────────────────────────────────────────────────────────────────────────────

class _RecordButton extends StatelessWidget {
  final VoidCallback onTap;
  const _RecordButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: NafiaColors.negative,
          borderRadius: BorderRadius.circular(50),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, color: Colors.white, size: 18),
            SizedBox(width: 4),
            Text(
              'Record',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Debt Card
// ─────────────────────────────────────────────────────────────────────────────

class _DebtCard extends StatelessWidget {
  final _DebtEntry debt;
  const _DebtCard({required this.debt});

  @override
  Widget build(BuildContext context) {
    final fmt = '\$${debt.amount.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+\.)'), (m) => '${m[1]},')}';
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: NafiaShadows.card,
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Red left accent
            Container(
              width: 4,
              decoration: const BoxDecoration(
                color: NafiaColors.negative,
                borderRadius: BorderRadius.horizontal(left: Radius.circular(14)),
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
                          Text(
                            debt.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: NafiaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          RichText(
                            text: TextSpan(
                              text: 'Owed to: ',
                              style: const TextStyle(
                                fontSize: 13,
                                color: NafiaColors.textSecondary,
                              ),
                              children: [
                                TextSpan(
                                  text: debt.counterparty,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: NafiaColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (debt.dueDate != null || debt.notes != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                if (debt.dueDate != null) ...[
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 13,
                                    color: NafiaColors.textMuted,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Due: ${debt.dueDate}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: NafiaColors.textMuted,
                                    ),
                                  ),
                                ],
                                if (debt.notes != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    '"${debt.notes}"',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: NafiaColors.textMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      fmt,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: NafiaColors.negative,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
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
// Loan Card
// ─────────────────────────────────────────────────────────────────────────────

class _LoanCard extends StatelessWidget {
  final _LoanEntry loan;
  const _LoanCard({required this.loan});

  @override
  Widget build(BuildContext context) {
    final fmt = '\$${loan.amount.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+\.)'), (m) => '${m[1]},')}';
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: NafiaShadows.card,
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 4,
              decoration: const BoxDecoration(
                color: NafiaColors.positive,
                borderRadius: BorderRadius.horizontal(left: Radius.circular(14)),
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
                          Text(
                            loan.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: NafiaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          RichText(
                            text: TextSpan(
                              text: 'Owed by: ',
                              style: const TextStyle(
                                fontSize: 13,
                                color: NafiaColors.textSecondary,
                              ),
                              children: [
                                TextSpan(
                                  text: loan.counterparty,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: NafiaColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (loan.dueDate != null || loan.notes != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                if (loan.dueDate != null) ...[
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 13,
                                    color: NafiaColors.textMuted,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Due: ${loan.dueDate}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: NafiaColors.textMuted,
                                    ),
                                  ),
                                ],
                                if (loan.notes != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    '"${loan.notes}"',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: NafiaColors.textMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      fmt,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: NafiaColors.positive,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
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
// Pledge Card
// ─────────────────────────────────────────────────────────────────────────────

class _PledgeCard extends StatelessWidget {
  final _PledgeEntry pledge;
  const _PledgeCard({required this.pledge});

  @override
  Widget build(BuildContext context) {
    final fmt = '\$${pledge.amount.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+\.)'), (m) => '${m[1]},')}';
    final accentColor = pledge.fulfilled ? NafiaColors.positive : NafiaColors.warning;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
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
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  pledge.title,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: NafiaColors.textPrimary,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: pledge.fulfilled
                                      ? NafiaColors.positiveSurface
                                      : NafiaColors.warningSurface,
                                  borderRadius: BorderRadius.circular(50),
                                ),
                                child: Text(
                                  pledge.fulfilled ? 'Fulfilled' : 'Pending',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: accentColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          RichText(
                            text: TextSpan(
                              text: 'For: ',
                              style: const TextStyle(
                                fontSize: 13,
                                color: NafiaColors.textSecondary,
                              ),
                              children: [
                                TextSpan(
                                  text: pledge.cause,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: NafiaColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (pledge.dueDate != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(
                                  Icons.access_time_rounded,
                                  size: 13,
                                  color: NafiaColors.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  pledge.dueDate!,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: NafiaColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      fmt,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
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
// Sadaqah tab content (redirect)
// ─────────────────────────────────────────────────────────────────────────────

class _SadaqahTabContent extends StatelessWidget {
  final VoidCallback onNavigate;
  const _SadaqahTabContent({required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                gradient: NafiaGradients.brandSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 36),
            ),
            const SizedBox(height: 20),
            const Text(
              'Sadaqah',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: NafiaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Donate to mosques and causes, manage recurring giving, and review your donation history.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: NafiaColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: onNavigate,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                decoration: BoxDecoration(
                  gradient: NafiaGradients.brandSoft,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Text(
                  'Open Sadaqah',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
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
// Zakat tab content (redirect)
// ─────────────────────────────────────────────────────────────────────────────

class _ZakatTabContent extends StatelessWidget {
  final VoidCallback onNavigate;
  const _ZakatTabContent({required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.star_rounded, color: Color(0xFFD97706), size: 36),
            ),
            const SizedBox(height: 20),
            const Text(
              'Zakat',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: NafiaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Calculate your annual Zakat based on your nisab, give to verified causes, and track your obligations.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: NafiaColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: onNavigate,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFD97706),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Text(
                  'Open Zakat',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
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
// Legacy card widget (kept for backwards compat)
// ─────────────────────────────────────────────────────────────────────────────

class _DeenCard extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _DeenCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NafiaColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: NafiaColors.brandLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text(emoji, style: const TextStyle(fontSize: 24)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: NafiaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: NafiaColors.textMuted,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
