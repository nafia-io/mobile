import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../top_toast.dart';

/// Longest name the server accepts (`MAX_DISPLAY_NAME_LENGTH` in the API).
const kMaxNameLength = 80;

/// Asks for (or edits) the user's full name in a bottom sheet.
///
/// Two voices over one form. [playful] is the first-time ask on Profile — warm,
/// a little cheeky, with a way out that is itself a joke ("Maybe later,
/// inshaAllah" — which every Muslim knows can mean anything). The edit voice is
/// plain: someone who tapped their name in the header came to change a name, not to be
/// entertained.
///
/// Resolves to the name the server stored (trimmed, whitespace collapsed), or
/// **null if dismissed** — abandon, never "set it to nothing".
///
/// [onSave] does the actual write and returns what was stored; it is a seam so
/// the sheet is testable without HTTP. If it throws, the sheet stays open with the
/// text intact and says so — a failed save must not cost someone their typing.
Future<String?> showNameSheet(
  BuildContext context, {
  required Future<String> Function(String name) onSave,
  String? initialName,
  bool playful = false,
  String? title,
  String? description,
  String? hintText,
  String? failureMessage,
  IconData? icon,
  bool allowEmpty = false,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => NameSheet(
      onSave: onSave,
      initialName: initialName,
      playful: playful,
      title: title,
      description: description,
      hintText: hintText,
      failureMessage: failureMessage,
      icon: icon,
      allowEmpty: allowEmpty,
    ),
  );
}

class NameSheet extends StatefulWidget {
  const NameSheet({
    super.key,
    required this.onSave,
    this.initialName,
    this.playful = false,
    this.title,
    this.description,
    this.hintText,
    this.failureMessage,
    this.icon,
    this.allowEmpty = false,
  });

  final Future<String> Function(String name) onSave;
  final String? initialName;
  final bool playful;

  /// Overrides for naming something other than the user (an account, an asset);
  /// all null means the person's own name, with its autofill hint.
  final String? title;
  final String? description;
  final String? hintText;
  final String? failureMessage;
  final IconData? icon;

  /// A blank save is allowed; the caller reads it as "put the default back".
  final bool allowEmpty;

  @override
  State<NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<NameSheet> {
  late final TextEditingController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _typed => _controller.text.trim();

  /// Saving an unchanged name is just closing — nothing to send.
  bool get _canSave =>
      !_saving &&
      (widget.allowEmpty || _typed.isNotEmpty) &&
      _typed != (widget.initialName ?? '');

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    try {
      final stored = await widget.onSave(_typed);
      if (mounted) Navigator.pop(context, stored);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTopToast(
        context,
        message:
            widget.failureMessage ??
            "Couldn't save your name. Please try again.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final playful = widget.playful;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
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
              if (playful) ...[
                Text(
                  'ما اسمك؟',
                  textDirection: TextDirection.rtl,
                  style: NafiaArabicText.style(
                    fontSize: 20,
                    color: NafiaColors.gold,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                widget.title ??
                    (playful ? 'Salaam… and you are?' : 'Your name'),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.description ??
                    (playful
                        ? "We've been calling you “habibi” behind your back, but "
                              'even we know that won\'t last. What should we call '
                              'you, inshaAllah?'
                        : 'This is how Nafia greets you.'),
                style: TextStyle(
                  fontSize: 14,
                  color: context.nc.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _controller,
                autofocus: true,
                enabled: !_saving,
                maxLength: kMaxNameLength,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                autofillHints: widget.title == null
                    ? const [AutofillHints.name]
                    : null,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
                style: TextStyle(
                  color: context.nc.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  hintText: widget.hintText ?? 'Your full name',
                  hintStyle: TextStyle(
                    color: context.nc.textMuted,
                    fontSize: 16,
                  ),
                  counterText: '',
                  prefixIcon: Icon(
                    widget.icon ?? Icons.person_outline_rounded,
                    size: 20,
                    color: context.nc.textMuted,
                  ),
                  filled: true,
                  fillColor: context.nc.muted,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: NafiaColors.brand,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 16,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _canSave ? _save : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: NafiaColors.brand,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: context.nc.muted,
                  disabledForegroundColor: context.nc.textMuted,
                  minimumSize: const Size(double.infinity, 54),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        playful ? 'Save my name' : 'Save',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  backgroundColor: context.nc.muted,
                  foregroundColor: context.nc.textSecondary,
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  playful ? 'Maybe later, inshaAllah' : 'Cancel',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textSecondary,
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
