import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../models/charity_organization.dart';
import '../../../providers/charity_organizations_provider.dart';
import '../../../services/location_service.dart';
import '../../animated_banner.dart';
import '../../empty_state_placeholder.dart';
import '../../fetch_error.dart';
import '../../goals/create/create_widgets.dart';
import '../../tap_scale_button.dart';
import 'donate_parts.dart';
import 'location_prompt.dart';

/// Question 1: which masjid. Search by name, city or ZIP always works; location only changes the
/// order (nearest first) and adds distances. Location is offered with a reason and asked for only
/// when the user taps for it; coming back from Settings with it switched on is picked up at once.
class DonateMasjidStep extends ConsumerStatefulWidget {
  final int? selectedId;
  final ValueChanged<CharityOrganization> onPicked;

  /// Units for distances; defaults to the phone's region.
  final bool? miles;

  const DonateMasjidStep({super.key, required this.onPicked, this.selectedId, this.miles});

  @override
  ConsumerState<DonateMasjidStep> createState() => _DonateMasjidStepState();
}

class _DonateMasjidStepState extends ConsumerState<DonateMasjidStep> with WidgetsBindingObserver {
  final _search = TextEditingController();
  Timer? _debounce;
  bool _promptDismissed = false;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _search.text = ref.read(charityOrganizationsProvider).searchQuery;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(charityOrganizationsProvider.notifier).recheckLocation();
    }
  }

  void _onChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      ref.read(charityOrganizationsProvider.notifier).fetch(search: value.trim());
    });
  }

  void _clear() {
    _search.clear();
    _debounce?.cancel();
    setState(() {});
    ref.read(charityOrganizationsProvider.notifier).fetch(search: '');
  }

  Future<void> _allow(LocationPermissionResult status) async {
    final notifier = ref.read(charityOrganizationsProvider.notifier);
    // Allowed-but-not-found and not-asked-yet both just ask again; only a refusal needs Settings.
    if (status == LocationPermissionResult.deniedCanRetry || status == LocationPermissionResult.granted) {
      setState(() => _asking = true);
      await notifier.requestLocation();
      if (mounted) setState(() => _asking = false);
    } else {
      await notifier.openLocationSettings();
    }
  }

  /// iOS adds "Scan Text" (Live Text) to an empty field's menu; it has no use in a masjid search.
  static Widget _menu(BuildContext context, EditableTextState state) {
    final items = state.contextMenuButtonItems.where((i) => i.type != ContextMenuButtonType.liveTextInput).toList();
    return AdaptiveTextSelectionToolbar.buttonItems(anchors: state.contextMenuAnchors, buttonItems: items);
  }

  /// Asks for the next page once the end of the list is within a couple of screens, whether
  /// from scrolling or from the list not filling the screen yet.
  bool _nearEnd(Notification n) {
    final ScrollMetrics? m = switch (n) {
      ScrollNotification() => n.metrics,
      ScrollMetricsNotification() => n.metrics,
      _ => null,
    };
    if (m != null && m.axis == Axis.vertical && m.extentAfter < 200) {
      ref.read(charityOrganizationsProvider.notifier).loadMore();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final state = ref.watch(charityOrganizationsProvider);
    final miles = widget.miles ?? CharityOrganization.regionUsesMiles();
    final status = state.locationStatus;
    final searching = _search.text.trim().isNotEmpty;
    final located = state.hasLocation;
    // Not located, and either not allowed or allowed but no position came back.
    final canOfferLocation =
        !located && status != null && (status != LocationPermissionResult.granted || state.locationNotFound);
    final showPrompt = canOfferLocation && !searching && !_promptDismissed;
    final showHint = canOfferLocation && searching && state.orgs.isNotEmpty;
    final findingLocation = state.locating && !located;
    final orgs = state.orgs;
    final firstLoad = !state.loaded && state.error == null;

    final String label;
    if (searching) {
      final n = orgs.length;
      label = '${n == 1 ? '1 result' : '$n results'} · ${located ? 'nearest first' : 'A–Z'}';
    } else {
      label = located ? 'Nearest to you' : 'All masjids · A–Z';
    }

    return NotificationListener<Notification>(
      onNotification: _nearEnd,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CreateHeading(title: 'Which masjid?', subtitle: 'Tap one and we’ll go on to its funds.'),
                  const SizedBox(height: 18),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: nc.surface,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: NafiaShadows.card,
                    ),
                    child: TextField(
                      key: const Key('donate-masjid-search'),
                      controller: _search,
                      onChanged: _onChanged,
                      autocorrect: false,
                      textInputAction: TextInputAction.search,
                      contextMenuBuilder: _menu,
                      style: TextStyle(fontSize: 14.5, color: nc.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Search by name, city or ZIP',
                        hintStyle: TextStyle(fontSize: 14.5, color: nc.textMuted),
                        filled: true,
                        fillColor: Colors.transparent,
                        prefixIcon: Icon(Icons.search_rounded, size: 20, color: nc.textSecondary),
                        suffixIcon: searching
                            ? IconButton(
                                tooltip: 'Clear search',
                                icon: Icon(Icons.close_rounded, size: 18, color: nc.textSecondary),
                                onPressed: _clear,
                              )
                            : null,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ),
                  AnimatedBanner(
                    visible: showPrompt,
                    margin: const EdgeInsets.only(top: 14),
                    child: showPrompt
                        ? LocationPrompt(
                            status: status,
                            busy: _asking,
                            onAllow: () => _allow(status),
                            onDismiss: () => setState(() => _promptDismissed = true),
                          )
                        : null,
                  ),
                  const SizedBox(height: 22),
                  DonateSectionLabel(
                    label,
                    trailing: located && !searching
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.near_me_outlined, size: 14, color: nc.positive),
                              const SizedBox(width: 4),
                              Text(
                                'Using your location',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: nc.positive),
                              ),
                            ],
                          )
                        : findingLocation
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.location_searching, size: 14, color: nc.textMuted),
                              const SizedBox(width: 4),
                              Text(
                                'Finding your location…',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: nc.textMuted),
                              ),
                            ],
                          )
                        : null,
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          if (firstLoad)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              sliver: SliverList.separated(
                itemCount: 5,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, _) => const MasjidRowSkeleton(),
              ),
            )
          else if (state.error != null && orgs.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: FetchErrorState(
                  title: 'Couldn’t load masjids',
                  subtitle: 'Check your connection and try again.',
                  onRetry: () => ref.read(charityOrganizationsProvider.notifier).fetch(),
                ),
              ),
            )
          else if (orgs.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: EmptyStatePlaceholder(
                  icon: Icons.mosque_outlined,
                  title: searching ? 'No masjids match' : 'No masjids yet',
                  subtitle: searching ? 'Try a different name, city or ZIP.' : 'Masjids will show up here, inshaAllah.',
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              sliver: SliverOpacity(
                // A new search is on its way: the rows stay put, dimmed, instead of a skeleton flash.
                opacity: state.isLoading ? 0.55 : 1,
                sliver: SliverList.separated(
                  itemCount: orgs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => MasjidRow(
                    key: ValueKey('masjid-${orgs[i].id}'),
                    org: orgs[i],
                    miles: miles,
                    selected: orgs[i].id == widget.selectedId,
                    onTap: () => widget.onPicked(orgs[i]),
                  ),
                ),
              ),
            ),
          if (state.orgs.isNotEmpty && (state.isLoadingMore || state.loadMoreFailed))
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
              sliver: SliverToBoxAdapter(
                child: state.loadMoreFailed
                    ? _RetryTile(onTap: () => ref.read(charityOrganizationsProvider.notifier).retryLoadMore())
                    : const Column(children: [MasjidRowSkeleton(), SizedBox(height: 10), MasjidRowSkeleton()]),
              ),
            ),
          if (showHint)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              sliver: SliverToBoxAdapter(
                child: LocationHint(retry: state.locationNotFound, onTap: () => _allow(status)),
              ),
            ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
        ],
      ),
    );
  }
}

/// Shown at the end of the list when the next page could not be fetched; the rows above stay.
class _RetryTile extends StatelessWidget {
  final VoidCallback onTap;
  const _RetryTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: 'Couldn’t load more masjids. Try again',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          key: const Key('donate-load-more-retry'),
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: nc.muted.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(16)),
          child: Text(
            'Couldn’t load more · Tap to retry',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: nc.brandAccent),
          ),
        ),
      ),
    );
  }
}
