import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../goal_icon.dart';
import 'create_widgets.dart';

/// Question 3 (saving): what to call it. The icon sits big above the field so it reads as *this*
/// goal; the name is already filled from the icon and the keyboard is open on it.
class GoalNameStep extends ConsumerStatefulWidget {
  final VoidCallback onSubmit;
  const GoalNameStep({super.key, required this.onSubmit});

  @override
  ConsumerState<GoalNameStep> createState() => _GoalNameStepState();
}

class _GoalNameStepState extends ConsumerState<GoalNameStep> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: ref.read(goalDraftProvider).name);
    _c.selection = TextSelection.collapsed(offset: _c.text.length);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final icon = ref.watch(goalDraftProvider.select((d) => d.icon));
    final tone = (icon?.tone ?? GoalTone.brand).color(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CreateRings(
          height: 190,
          color: tone,
          child: GoalIconBadge(icon: icon, emoji: '🎯', size: 88),
        ),
        const CreateHeading(
          title: 'Name your goal',
          subtitle: 'We suggested one from the icon. Make it yours.',
        ),
        const SizedBox(height: 20),
        TextField(
          key: const Key('goal-name-field'),
          controller: _c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          maxLength: 80,
          onChanged: ref.read(goalDraftProvider.notifier).setName,
          onSubmitted: (_) => widget.onSubmit(),
          cursorColor: nc.brandAccent,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: nc.textPrimary),
          decoration: InputDecoration(
            hintText: 'e.g. Emergency fund',
            counterText: '',
            filled: true,
            fillColor: nc.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: nc.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: nc.brandAccent, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}
