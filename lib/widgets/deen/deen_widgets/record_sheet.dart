part of '../deen_widgets.dart';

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
    String currency,
    bool createGoal,
  )
  onSave;

  /// The currency the amount starts in: the existing row's when editing (an edit
  /// never re-denominates a debt, so the picker is hidden), the user's reporting
  /// currency when creating — where the user can change it via the picker.
  final String currency;

  const _RecordSheet({required this.type, this.existing, required this.currency, required this.onSave});

  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _counterpartyCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  DateTime? _dueDate;
  late String _currency = widget.currency;
  bool _createGoal = false;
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
    final valid =
        _descCtrl.text.trim().isNotEmpty &&
        (double.tryParse(_amountCtrl.text) ?? 0) > 0 &&
        _counterpartyCtrl.text.trim().isNotEmpty;
    // The pay-down toggle shows a live figure from the amount, so it follows every keystroke.
    if (valid != _isValid || _createGoal) setState(() => _isValid = valid);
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
      AmanahType.DEBT_OWED => (
        'Record a Debt Owed',
        'Something you owe to someone',
        'OWED TO (PERSON)',
        'e.g. Borrowed for car repair',
      ),
      AmanahType.LOAN_GIVEN => (
        'Record a Loan Given',
        'Money you lent to someone',
        'OWED BY (PERSON)',
        'e.g. Lent for rent payment',
      ),
      AmanahType.PLEDGE => (
        'Record a Pledge',
        'A charitable commitment you made',
        'PLEDGED TO (CAUSE)',
        'e.g. Donation to masjid renovation',
      ),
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
                  decoration: BoxDecoration(color: context.nc.border, borderRadius: BorderRadius.circular(2)),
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
                        Text(subtitle, style: TextStyle(fontSize: 13, color: context.nc.textSecondary)),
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
              if (!isEdit) ...[
                _fieldLabel(context, 'CURRENCY'),
                const SizedBox(height: 6),
                _CurrencyField(
                  code: _currency,
                  onTap: () async {
                    final picked = await showCurrencyPickerSheet(
                      context,
                      selected: _currency,
                      title: 'Debt / loan currency',
                      subtitle:
                          'The currency this is owed in. It\'s recorded as-is and '
                          'shown converted to your reporting currency where possible.',
                    );
                    if (picked != null && picked != _currency) {
                      setState(() => _currency = picked);
                    }
                  },
                ),
                const SizedBox(height: 16),
              ],
              _fieldLabel(context, 'AMOUNT (${currencySymbolFor(_currency)})'),
              const SizedBox(height: 6),
              AmountInput(
                controller: _amountCtrl,
                currencyCode: _currency,
                hint: '0.00',
                validator: (d) => d == null || d <= 0 ? 'Enter a valid amount > 0' : null,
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
              DatePickerField(date: _dueDate, onChanged: (d) => setState(() => _dueDate = d)),
              if (!isEdit && widget.type == AmanahType.DEBT_OWED) ...[
                const SizedBox(height: 16),
                _PayDownGoalToggle(
                  on: _createGoal,
                  amount: double.tryParse(_amountCtrl.text),
                  dueDate: _dueDate,
                  currency: _currency,
                  onChanged: (v) => setState(() => _createGoal = v),
                ),
              ],
              const SizedBox(height: 16),
              _fieldLabel(context, 'NOTES (OPTIONAL)'),
              const SizedBox(height: 6),
              _buildTextField(controller: _notesCtrl, hint: 'Any additional details', maxLines: 2),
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
    final dueDateStr = _dueDate != null ? formatIsoDate(_dueDate!) : null;
    try {
      await widget.onSave(
        _descCtrl.text.trim(),
        double.parse(_amountCtrl.text),
        _counterpartyCtrl.text.trim(),
        dueDateStr,
        _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        _currency,
        _createGoal && widget.type == AmanahType.DEBT_OWED && widget.existing == null,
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
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: context.nc.negative, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: context.nc.negative, width: 1.5),
        ),
      ),
    );
  }

  Widget _typeIcon(AmanahType type) {
    final (emoji, bg) = switch (type) {
      AmanahType.DEBT_OWED => ('📥', context.nc.negativeSurface),
      AmanahType.LOAN_GIVEN => ('📤', context.nc.positiveSurface),
      AmanahType.PLEDGE => ('🤲', context.nc.warningSurface),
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
      case AmanahType.DEBT_OWED:
        return context.nc.negative;
      case AmanahType.LOAN_GIVEN:
        return NafiaColors.brand;
      case AmanahType.PLEDGE:
        return NafiaColors.gold;
    }
  }
}

Widget _fieldLabel(BuildContext context, String label) => Text(
  label,
  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: context.nc.textMuted, letterSpacing: 0.8),
);

/// A read-only, field-styled row that opens the currency picker on tap — used in
/// the create-record sheet so a debt/loan can be recorded in a currency other
/// than the user's reporting one (defaulting to it).
class _CurrencyField extends StatelessWidget {
  final String code;
  final VoidCallback onTap;
  const _CurrencyField({required this.code, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final up = code.toUpperCase();
    final name = kCommonCurrencies.firstWhere((c) => c.$1 == up, orElse: () => (up, up)).$2;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Text(
              up,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
              ),
            ),
            Icon(Icons.unfold_more_rounded, size: 18, color: context.nc.textMuted),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Date picker field
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// Amanah card skeleton
// ─────────────────────────────────────────────────────────────────────────────

class _AmanahCardSkeleton extends StatefulWidget {
  const _AmanahCardSkeleton();

  @override
  State<_AmanahCardSkeleton> createState() => _AmanahCardSkeletonState();
}

class _AmanahCardSkeletonState extends State<_AmanahCardSkeleton> with SingleTickerProviderStateMixin {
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
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: glassSurfaceDecoration(context, radius: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: context.nc.borderLight, borderRadius: BorderRadius.circular(11)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(height: 14, width: double.infinity),
                      const SizedBox(height: 8),
                      _bar(height: 11, width: 120),
                      const SizedBox(height: 12),
                      _bar(height: 6, width: double.infinity),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _bar(height: 14, width: 56),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar({required double height, required double width}) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(color: context.nc.borderLight, borderRadius: BorderRadius.circular(6)),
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
      decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(50)),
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
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.nc.surface,
                    borderRadius: const BorderRadius.all(Radius.circular(50)),
                    boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))],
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
                              color: isActive ? context.nc.textPrimary : context.nc.textSecondary,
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
