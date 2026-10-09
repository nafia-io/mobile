import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../models/charity_organization.dart';
import '../../../providers/charity_organizations_provider.dart';
import '../../donations/donate/fund_step.dart';
import '../../donations/donate/masjid_step.dart';
import '../../nafia_app_bar.dart';
import '../../top_toast.dart';

const _kPickPause = Duration(milliseconds: 180);
const _kSlide = Duration(milliseconds: 320);

/// Which masjid, then which of its funds: the donate flow's two questions, returning the pair.
Future<(CharityOrganization, CharityFund)?> pickRoundUpFund(BuildContext context, {required Set<int> excluded}) {
  return Navigator.of(
    context,
    rootNavigator: true,
  ).push<(CharityOrganization, CharityFund)>(MaterialPageRoute(builder: (_) => RoundUpFundPicker(excluded: excluded)));
}

class RoundUpFundPicker extends ConsumerStatefulWidget {
  /// Funds already in the split.
  final Set<int> excluded;
  const RoundUpFundPicker({super.key, this.excluded = const {}});

  @override
  ConsumerState<RoundUpFundPicker> createState() => _RoundUpFundPickerState();
}

class _RoundUpFundPickerState extends ConsumerState<RoundUpFundPicker> {
  final _pages = PageController();
  int _index = 0;
  int _nav = 0;
  CharityOrganization? _org;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(charityOrganizationsProvider.notifier)
          .initialize(firstPageSize: charityFirstPageSize(MediaQuery.sizeOf(context).height));
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int i) {
    _nav++;
    FocusScope.of(context).unfocus();
    setState(() => _index = i);
    if (_pages.hasClients) _pages.animateToPage(i, duration: _kSlide, curve: Curves.easeOutCubic);
  }

  void _back() => _index > 0 ? _goTo(0) : Navigator.of(context).maybePop();

  void _pickMasjid(CharityOrganization org) {
    HapticFeedback.selectionClick();
    setState(() => _org = org);
    ref.read(charityOrganizationProfileProvider(org.id));
    final mark = ++_nav;
    Timer(_kPickPause, () {
      if (mounted && mark == _nav) _goTo(1);
    });
  }

  void _pickFund(CharityFund fund) {
    HapticFeedback.selectionClick();
    final org = _org;
    if (org == null) return;
    final mark = ++_nav;
    Timer(_kPickPause, () {
      if (mounted && mark == _nav) Navigator.of(context).pop((org, fund));
    });
  }

  void _unavailable(CharityFund fund) {
    HapticFeedback.lightImpact();
    showTopToast(
      context,
      message: widget.excluded.contains(fund.id)
          ? 'That fund is already in your split.'
          : 'This fund isn’t taking donations yet. Try another, or check back soon.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final org = _org;
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: context.nc.scaffold,
        appBar: NafiaAppBar(title: 'Add a fund', onBack: _back),
        body: PageView(
          controller: _pages,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            DonateMasjidStep(key: const ValueKey('roundup-pick-masjid'), selectedId: org?.id, onPicked: _pickMasjid),
            if (org == null)
              const SizedBox.shrink()
            else
              SingleChildScrollView(
                key: const ValueKey('roundup-pick-fund'),
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: SafeArea(
                  top: false,
                  child: DonateFundStep(
                    org: org,
                    subtitle: 'Tap one to add it to your round-ups.',
                    excludedFundIds: widget.excluded,
                    onPicked: _pickFund,
                    onUnavailable: _unavailable,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
