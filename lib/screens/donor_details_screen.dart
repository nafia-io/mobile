import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/tax_receipt.dart';
import '../providers/donor_profile_provider.dart';
import '../services/api_service.dart';
import '../widgets/donations/donations_widgets.dart';
import '../widgets/goals/create/create_widgets.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/rules/option_picker_sheet.dart';
import '../widgets/tax_receipts/donor_form_parts.dart';
import '../widgets/top_toast.dart';
import '../widgets/wizard_bottom_bar.dart';

/// The legal name and mailing address a tax receipt prints, asked for before anyone can give or set
/// up round-ups. Two questions, one per screen, the donate flow's grammar:
///
///  1. **Your legal name** — prefilled from the account's name, with a required confirmation that it
///     *is* the legal name, because a receipt in any other name can be refused by the tax authority
///     and an issued receipt cannot be changed.
///  2. **Your mailing address** — found through address search and *verified by the server* before
///     it can be saved; typed-in addresses go through the same check, and a tidied or incomplete
///     one is shown back ("Did you mean…", "Add your unit") rather than silently accepted.
///
/// Resolves `true` through `context.pop(true)` once saved; a dismissal resolves null.
class DonorDetailsScreen extends ConsumerStatefulWidget {
  const DonorDetailsScreen({super.key});

  @override
  ConsumerState<DonorDetailsScreen> createState() => _DonorDetailsScreenState();
}

enum _AddressMode { search, manual }

class _DonorDetailsScreenState extends ConsumerState<DonorDetailsScreen> {
  static const _debounce = Duration(milliseconds: 280);

  final _pages = PageController();
  int _step = 0;

  // ── Name ────────────────────────────────────────────────────────────────
  final _first = TextEditingController();
  final _middle = TextEditingController();
  final _last = TextEditingController();
  bool _legalConfirmed = false;
  bool _prefilled = false;

  // ── Address ─────────────────────────────────────────────────────────────
  String _country = 'CA';
  _AddressMode _mode = _AddressMode.search;
  final _search = TextEditingController();
  final _unit = TextEditingController();
  final _manualLine1 = TextEditingController();
  final _manualCity = TextEditingController();
  final _manualPostal = TextEditingController();
  String? _manualRegion;
  Timer? _timer;
  int _searchSeq = 0;
  String _session = _newSession();
  List<AddressSuggestion> _suggestions = const [];
  bool _searching = false;
  bool _searchFailed = false;
  bool _loadingDetails = false;

  /// The address the server confirmed (without the unit, which is typed separately).
  PostalAddress? _address;

  /// What the server would rather we used, when it tidied the address.
  PostalAddress? _proposal;
  bool _needsUnit = false;
  bool _confirmNoUnit = false;

  /// The postal code and province/state disagree; the donor has been shown it and may vouch for it.
  PostalAddress? _suspect;
  String? _suspectMessage;
  bool _confirmAsEntered = false;

  /// "This is where I receive mail" — the donor's own word for an address nothing could look up.
  bool _attested = false;
  bool _checking = false;
  bool _saving = false;
  String? _error;
  String? _manualError;

  static String _newSession() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(donorProfileProvider.notifier).ensureLoaded();
      if (mounted) _prefill();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    for (final c in [_first, _middle, _last, _search, _unit, _manualLine1, _manualCity, _manualPostal]) {
      c.dispose();
    }
    super.dispose();
  }

  void _prefill() {
    if (_prefilled) return;
    final s = ref.read(donorProfileProvider);
    final p = s.profile;
    setState(() {
      _prefilled = true;
      if (p != null) {
        _first.text = p.firstName;
        _middle.text = p.middleInitial ?? '';
        _last.text = p.lastName;
        _country = p.country;
        _address = PostalAddress(
          addressLine1: p.addressLine1,
          city: p.city,
          region: p.region,
          postalCode: p.postalCode,
          country: p.country,
        );
        _unit.text = p.addressLine2 ?? '';
        // Editing: the donor has already vouched for the name once.
        _legalConfirmed = false;
        _attested = true;
      } else {
        _first.text = s.suggestedFirstName ?? '';
        _last.text = s.suggestedLastName ?? '';
      }
      // No lookup on the server: open on the form rather than a search box that can never answer.
      if (!s.addressSearch) _mode = _AddressMode.manual;
    });
  }

  /// Addresses are typed in (nothing looks them up), so the donor vouches for them.
  bool get _typedIn => !ref.read(donorProfileProvider).addressSearch;

  // ── Steps ───────────────────────────────────────────────────────────────

  bool get _nameValid =>
      isPlausibleName(_first.text) &&
      isPlausibleName(_last.text) &&
      (_middle.text.trim().isEmpty || RegExp(r'^\p{L}$', unicode: true).hasMatch(_middle.text.trim()));

  bool get _canContinueName => _nameValid && _legalConfirmed;

  bool get _unitSatisfied => !_needsUnit || _unit.text.trim().isNotEmpty || _confirmNoUnit;

  bool get _canSave =>
      _address != null && _proposal == null && _unitSatisfied && (!_typedIn || _attested) && !_saving;

  void _goTo(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
    _pages.animateToPage(step, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  void _back() {
    if (_step > 0) {
      _goTo(_step - 1);
    } else {
      context.pop();
    }
  }

  // ── Address lookup ──────────────────────────────────────────────────────

  void _onSearchChanged(String text) {
    _timer?.cancel();
    final q = text.trim();
    if (q.length < 3) {
      setState(() {
        _suggestions = const [];
        _searching = false;
        _searchFailed = false;
      });
      return;
    }
    setState(() => _searching = true);
    _timer = Timer(_debounce, () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    final seq = ++_searchSeq;
    try {
      final found = await ref
          .read(donorProfileApiProvider)
          .suggest(query: q, session: _session, country: _country);
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _suggestions = found;
        _searching = false;
        _searchFailed = false;
      });
    } catch (_) {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _suggestions = const [];
        _searching = false;
        _searchFailed = true;
      });
    }
  }

  Future<void> _pick(AddressSuggestion s) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _loadingDetails = true;
      _error = null;
    });
    try {
      final api = ref.read(donorProfileApiProvider);
      final details = await api.details(id: s.id, session: _session);
      _session = _newSession(); // a session ends with the details call it paid for
      if (!mounted) return;
      await _verify(details, from: _AddressMode.search);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDetails = false;
        _error = 'We couldn’t load that address. Try another, or enter it yourself.';
      });
    }
  }

  /// Runs [candidate] past the server and puts the answer on screen.
  Future<void> _verify(PostalAddress candidate, {required _AddressMode from}) async {
    setState(() {
      _checking = true;
      _error = null;
      _manualError = null;
    });
    try {
      final check = await ref.read(donorProfileApiProvider).validate(candidate);
      if (!mounted) return;
      switch (check.verdict) {
        case AddressVerdict.confirmed:
          _accept(check.address ?? candidate);
        case AddressVerdict.corrected:
          setState(() {
            _loadingDetails = false;
            _checking = false;
            _proposal = check.address ?? candidate;
            _address = null;
          });
        case AddressVerdict.needsUnit:
          _accept(check.address ?? candidate, needsUnit: true);
        case AddressVerdict.looksWrong:
          setState(() {
            _loadingDetails = false;
            _checking = false;
            _address = null;
            _proposal = null;
            _suspect = check.address ?? candidate;
            _suspectMessage = check.message;
          });
        case AddressVerdict.unconfirmed:
          setState(() {
            _loadingDetails = false;
            _checking = false;
            _address = null;
            if (from == _AddressMode.manual) {
              _manualError = check.message ?? 'We couldn’t confirm that address. Check the street, city and postal code.';
            } else {
              _mode = _AddressMode.manual;
              _manualLine1.text = candidate.addressLine1;
              _manualCity.text = candidate.city;
              _manualPostal.text = candidate.postalCode;
              _manualRegion = candidate.region;
              _manualError = check.message ?? 'We couldn’t confirm that address. Check it and try again.';
            }
          });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDetails = false;
        _checking = false;
        _error = e is ReceiptsUnavailableException
            ? e.message
            : 'We couldn’t check that address just now. Try again in a moment.';
      });
    }
  }

  void _accept(PostalAddress a, {bool needsUnit = false}) {
    setState(() {
      _address = a.copyWith(clearLine2: true);
      // A unit the lookup found rides along into the unit field.
      if (a.addressLine2 != null && a.addressLine2!.trim().isNotEmpty && _unit.text.trim().isEmpty) {
        _unit.text = a.addressLine2!;
      }
      _proposal = null;
      _suspect = null;
      _needsUnit = needsUnit;
      _confirmNoUnit = false;
      _loadingDetails = false;
      _checking = false;
      _country = a.country;
      _suggestions = const [];
      _search.clear();
    });
  }

  void _useProposal() {
    final p = _proposal;
    if (p == null) return;
    _accept(p);
  }

  /// The donor says the flagged address is right: it is saved as entered.
  void _confirmSuspect() {
    final s = _suspect;
    if (s == null) return;
    _confirmAsEntered = true;
    _accept(s);
  }

  /// Back to the form with what was typed still in it.
  void _editSuspect() {
    final s = _suspect;
    setState(() {
      if (s != null) _fillManual(s);
      _suspect = null;
      _suspectMessage = null;
      _confirmAsEntered = false;
      _mode = _AddressMode.manual;
    });
  }

  void _fillManual(PostalAddress a) {
    _manualLine1.text = a.addressLine1;
    _manualCity.text = a.city;
    _manualPostal.text = a.postalCode;
    _manualRegion = a.region;
    _country = a.country;
    if (a.addressLine2 != null && a.addressLine2!.trim().isNotEmpty) _unit.text = a.addressLine2!;
  }

  void _changeAddress() {
    final previous = _address ?? _proposal;
    setState(() {
      if (previous != null) _fillManual(previous);
      if (_typedIn) _mode = _AddressMode.manual;
      _address = null;
      _proposal = null;
      _suspect = null;
      _confirmAsEntered = false;
      _attested = false;
      _needsUnit = false;
      _confirmNoUnit = false;
      _unit.clear();
      _error = null;
    });
  }

  Future<void> _checkManual() async {
    final region = _manualRegion;
    final line1 = _manualLine1.text.trim();
    final city = _manualCity.text.trim();
    if (line1.isEmpty || city.isEmpty || region == null) {
      setState(() => _manualError = 'Fill in the street, city and ${_country == 'CA' ? 'province' : 'state'}.');
      return;
    }
    final postalError = validatePostalCode(_country, _manualPostal.text);
    if (postalError != null) {
      setState(() => _manualError = postalError);
      return;
    }
    FocusScope.of(context).unfocus();
    await _verify(
      PostalAddress(
        addressLine1: line1,
        addressLine2: _unit.text.trim().isEmpty ? null : _unit.text.trim(),
        city: city,
        region: region,
        postalCode: _manualPostal.text.trim(),
        country: _country,
      ),
      from: _AddressMode.manual,
    );
  }

  // ── Saving ──────────────────────────────────────────────────────────────

  Future<void> _save() async {
    final base = _address;
    if (base == null || !_canSave) return;
    final unit = _unit.text.trim();
    final address = unit.isEmpty ? base : base.copyWith(addressLine2: unit);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(donorProfileProvider.notifier)
          .save(
            firstName: _first.text.trim(),
            middleInitial: _middle.text.trim().isEmpty ? null : _middle.text.trim(),
            lastName: _last.text.trim(),
            address: address,
            confirmNoUnit: _confirmNoUnit,
            confirmAsEntered: _confirmAsEntered,
          );
      if (!mounted) return;
      showTopToast(context, message: 'Receipt details saved.');
      context.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final loading = ref.watch(donorProfileProvider.select((s) => s.isLoading && !s.loaded));
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) _back();
      },
      child: Scaffold(
        backgroundColor: nc.scaffold,
        appBar: NafiaAppBar(title: 'Receipt details', onBack: _back),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 4),
              child: GoalProgressBar(index: _step, total: 2, pages: _pages),
            ),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : PageView(
                      controller: _pages,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [_nameStep(context), _addressStep(context)],
                    ),
            ),
            _bar(),
          ],
        ),
      ),
    );
  }

  Widget _bar() {
    if (_step == 0) {
      return WizardBottomBar(
        buttonKey: const Key('donor-next'),
        label: 'Continue',
        helper: _legalConfirmed ? 'Next: your mailing address' : 'Confirm it’s your legal name to continue',
        enabled: _canContinueName,
        loading: false,
        onPressed: () => _goTo(1),
      );
    }
    return WizardBottomBar(
      buttonKey: const Key('address-save'),
      label: 'Save and continue',
      helper: _address == null
          ? (_typedIn ? 'Enter your address to continue' : 'Find your address to continue')
          : !_unitSatisfied
          ? 'Add your unit to continue'
          : (_typedIn && !_attested)
          ? 'Confirm it’s where you get mail'
          : 'Printed on every tax receipt',
      enabled: _canSave,
      loading: _saving,
      onPressed: _save,
    );
  }

  // ── Step 1: legal name ──────────────────────────────────────────────────

  Widget _nameStep(BuildContext context) {
    final nc = context.nc;
    return SingleChildScrollView(
      key: const Key('donor-name-step'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CreateHeading(
            title: 'Your legal name',
            subtitle:
                'Tax receipts must carry your legal name — the one on your government ID and your tax return.',
          ),
          const SizedBox(height: 20),
          DonorField(
            key: const Key('donor-first-name'),
            label: 'First name',
            controller: _first,
            autofillHints: const [AutofillHints.givenName],
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 112,
                child: DonorField(
                  key: const Key('donor-middle-initial'),
                  label: 'Initial',
                  hint: 'Optional',
                  controller: _middle,
                  maxLength: 1,
                  capitalization: TextCapitalization.characters,
                  autofillHints: const [AutofillHints.middleInitial],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DonorField(
                  key: const Key('donor-last-name'),
                  label: 'Last name',
                  controller: _last,
                  action: TextInputAction.done,
                  autofillHints: const [AutofillHints.familyName],
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          CreateNote(
            icon: Icons.priority_high_rounded,
            tint: nc.warningSurface,
            iconColor: nc.warning,
            text:
                'This matters. A receipt in any other name can be refused by the '
                'CRA or the IRS, and once a receipt is issued it can’t be changed.',
          ),
          const SizedBox(height: 14),
          CreateCard(
            key: const Key('donor-legal-confirm'),
            selected: _legalConfirmed,
            onTap: () => setState(() => _legalConfirmed = !_legalConfirmed),
            child: Row(
              children: [
                SelectMark(on: _legalConfirmed),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'This is my full legal name, exactly as it appears on my tax return.',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.35, color: nc.textPrimary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'We only use this to issue receipts on behalf of the charities you give to. '
            'It’s never shown to anyone else.',
            style: TextStyle(fontSize: 12, height: 1.4, color: nc.textMuted),
          ),
        ],
      ),
    );
  }

  // ── Step 2: mailing address ─────────────────────────────────────────────

  Widget _addressStep(BuildContext context) {
    final nc = context.nc;
    final address = _address;
    return SingleChildScrollView(
      key: const Key('donor-address-step'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CreateHeading(
            title: 'Your mailing address',
            subtitle: _typedIn
                ? 'Your home address, as it is on your tax return. Receipts print it exactly as you enter it.'
                : 'Your home address, as it is on your tax return. We check every address before we save it.',
          ),
          const SizedBox(height: 18),
          if (address == null) ...[
            SlidingSegmentedControl(
              labels: const ['Canada', 'US'],
              selectedIndex: _country == 'CA' ? 0 : 1,
              height: 48,
              fontSize: 13.5,
              onChanged: (i) => setState(() {
                _country = i == 0 ? 'CA' : 'US';
                _suggestions = const [];
                _manualRegion = null;
                _manualPostal.clear();
                _manualError = null;
                if (_search.text.trim().length >= 3) _onSearchChanged(_search.text);
              }),
            ),
            const SizedBox(height: 16),
          ],
          if (_suspect != null)
            _looksWrong(context, _suspect!)
          else if (_proposal != null)
            _didYouMean(context, _proposal!)
          else if (address != null)
            _confirmed(context, address)
          else if (_mode == _AddressMode.search)
            _searchPanel(context)
          else
            _manualPanel(context),
          if (_error != null) ...[
            const SizedBox(height: 14),
            CreateNote(
              icon: Icons.error_outline_rounded,
              tint: nc.negativeSurface,
              iconColor: nc.negative,
              text: _error!,
            ),
          ],
        ],
      ),
    );
  }

  Widget _searchPanel(BuildContext context) {
    final nc = context.nc;
    final typed = _search.text.trim().length >= 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const Key('address-search'),
          controller: _search,
          autofocus: false,
          textInputAction: TextInputAction.search,
          autofillHints: const [AutofillHints.fullStreetAddress],
          onChanged: _onSearchChanged,
          cursorColor: nc.brandAccent,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: nc.textPrimary),
          decoration: InputDecoration(
            hintText: 'Start typing your street address',
            prefixIcon: Icon(Icons.search_rounded, color: nc.textMuted),
            suffixIcon: (_searching || _loadingDetails || _checking)
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : null,
            filled: true,
            fillColor: nc.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: nc.border)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: nc.brandAccent, width: 2),
            ),
          ),
        ),
        if (_suggestions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            key: const Key('address-suggestions'),
            decoration: BoxDecoration(
              color: nc.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: NafiaShadows.card,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < _suggestions.length; i++)
                  AddressSuggestionRow(
                    key: Key('address-suggestion-${_suggestions[i].id}'),
                    suggestion: _suggestions[i],
                    last: i == _suggestions.length - 1,
                    onTap: () => _pick(_suggestions[i]),
                  ),
              ],
            ),
          ),
        ] else if (typed && !_searching && !_loadingDetails) ...[
          const SizedBox(height: 12),
          Text(
            _searchFailed
                ? 'Address search isn’t available right now. You can enter your address yourself.'
                : 'No matches yet. Keep typing, or enter your address yourself.',
            style: TextStyle(fontSize: 12.5, height: 1.4, color: nc.textSecondary),
          ),
        ],
        const SizedBox(height: 14),
        TextButton.icon(
          key: const Key('address-manual-link'),
          onPressed: () => setState(() {
            _mode = _AddressMode.manual;
            _error = null;
          }),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Can’t find it? Enter it yourself'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48), alignment: Alignment.centerLeft),
        ),
      ],
    );
  }

  Widget _manualPanel(BuildContext context) {
    final nc = context.nc;
    final regions = regionsFor(_country);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DonorField(
          key: const Key('manual-line1'),
          label: 'Street address',
          controller: _manualLine1,
          autofillHints: const [AutofillHints.streetAddressLine1],
          onChanged: (_) => setState(() => _manualError = null),
        ),
        const SizedBox(height: 14),
        DonorField(
          key: const Key('address-unit'),
          label: 'Apartment, suite or unit (optional)',
          controller: _unit,
          autofillHints: const [AutofillHints.streetAddressLine2],
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        DonorField(
          key: const Key('manual-city'),
          label: 'City',
          controller: _manualCity,
          autofillHints: const [AutofillHints.addressCity],
          onChanged: (_) => setState(() => _manualError = null),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: DonorPickerField(
                key: const Key('manual-region'),
                label: _country == 'CA' ? 'Province' : 'State',
                value: _manualRegion,
                placeholder: 'Choose',
                onTap: () async {
                  final picked = await showOptionPickerSheet<String>(
                    context,
                    title: _country == 'CA' ? 'Province or territory' : 'State',
                    options: regions.keys.toList(),
                    labelOf: (c) => '${regions[c]} ($c)',
                    selected: _manualRegion,
                  );
                  if (picked != null && mounted) setState(() => _manualRegion = picked);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DonorField(
                key: const Key('manual-postal'),
                label: _country == 'CA' ? 'Postal code' : 'ZIP code',
                controller: _manualPostal,
                capitalization: TextCapitalization.characters,
                action: TextInputAction.done,
                hint: _country == 'CA' ? 'M5V 3L9' : '02139',
                formatters: [PostalCodeFormatter(_country)],
                keyboardType: _country == 'CA' ? TextInputType.visiblePassword : TextInputType.number,
                autofillHints: const [AutofillHints.postalCode],
                onChanged: (_) => setState(() => _manualError = null),
                onSubmitted: (_) => _checkManual(),
              ),
            ),
          ],
        ),
        if (_manualError != null) ...[
          const SizedBox(height: 12),
          Text(_manualError!, key: const Key('manual-error'), style: TextStyle(fontSize: 12.5, color: nc.negative)),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton(
            key: const Key('address-check'),
            onPressed: _checking ? null : _checkManual,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(64, 50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              side: BorderSide(color: nc.brandAccent),
              foregroundColor: nc.brandAccent,
            ),
            child: _checking
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_typedIn ? 'Review address' : 'Check this address', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
        if (!_typedIn) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => setState(() {
              _mode = _AddressMode.search;
              _manualError = null;
            }),
            icon: const Icon(Icons.search_rounded, size: 18),
            label: const Text('Search for it instead'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48), alignment: Alignment.centerLeft),
          ),
        ],
      ],
    );
  }

  Widget _confirmed(BuildContext context, PostalAddress address) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConfirmedAddressCard(
          address: address,
          onChange: _changeAddress,
          verifiedLabel: _typedIn ? 'Address checked' : 'Address verified',
        ),
        const SizedBox(height: 16),
        DonorField(
          key: const Key('address-unit'),
          label: 'Apartment, suite or unit${_needsUnit ? '' : ' (optional)'}',
          hint: _needsUnit ? 'Required for this building' : 'e.g. Unit 1204',
          controller: _unit,
          action: TextInputAction.done,
          onChanged: (_) => setState(() {}),
        ),
        if (_needsUnit) ...[
          const SizedBox(height: 12),
          CreateNote(
            icon: Icons.apartment_rounded,
            tint: nc.warningSurface,
            iconColor: nc.warning,
            text: 'This building has several units. Add yours so your receipts reach you.',
          ),
          const SizedBox(height: 4),
          TextButton(
            key: const Key('address-no-unit'),
            onPressed: () => setState(() {
              _confirmNoUnit = !_confirmNoUnit;
              if (_confirmNoUnit) _unit.clear();
            }),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48), alignment: Alignment.centerLeft),
            child: Text(_confirmNoUnit ? '✓ There’s no unit number' : 'There’s no unit number'),
          ),
        ],
        if (_typedIn) ...[
          const SizedBox(height: 18),
          CreateCard(
            key: const Key('address-attest'),
            selected: _attested,
            onTap: () => setState(() => _attested = !_attested),
            child: Row(
              children: [
                SelectMark(on: _attested),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'This is my current mailing address, exactly as shown above.',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.35, color: nc.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _looksWrong(BuildContext context, PostalAddress suspect) {
    final nc = context.nc;
    return Column(
      key: const Key('address-looks-wrong'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CreateNote(
          icon: Icons.help_outline_rounded,
          tint: nc.warningSurface,
          iconColor: nc.warning,
          text: _suspectMessage ?? 'The postal code and the province or state don’t seem to match.',
        ),
        const SizedBox(height: 12),
        ConfirmedAddressCard(address: suspect, verified: false, onChange: _editSuspect),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            key: const Key('address-edit'),
            onPressed: _editSuspect,
            style: ElevatedButton.styleFrom(
              backgroundColor: NafiaColors.brand,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Fix the address', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          key: const Key('address-confirm-as-entered'),
          onPressed: _confirmSuspect,
          style: TextButton.styleFrom(minimumSize: const Size(48, 48), alignment: Alignment.centerLeft),
          child: const Text('It’s correct, use it as entered'),
        ),
      ],
    );
  }

  Widget _didYouMean(BuildContext context, PostalAddress proposal) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CreateNote(
          icon: Icons.auto_fix_high_rounded,
          tint: nc.brandLight,
          iconColor: nc.brandAccent,
          text: 'We tidied that address so mail can find you. Does this look right?',
        ),
        const SizedBox(height: 12),
        ConfirmedAddressCard(address: proposal, verified: false, onChange: _changeAddress),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            key: const Key('address-use-suggestion'),
            onPressed: _useProposal,
            style: ElevatedButton.styleFrom(
              backgroundColor: NafiaColors.brand,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Use this address', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }
}
