import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/tag.dart';
import '../providers/tags_provider.dart';
import '../providers/subscription_provider.dart';
import '../utils/category_color.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/tags/tag_editor_sheet.dart';

/// Settings → Tags: the full list of the user's tags. Tap a row to rename,
/// recolor, or delete it (delete lives in the editor sheet, behind a
/// confirmation, the same place Categories and Rules keep theirs).
class TagsScreen extends ConsumerWidget {
  const TagsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(tagsProvider);
    final tags = [...state.tags]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final isLoading = state.isLoading && tags.isEmpty;
    final hasError = !isLoading && state.error != null && tags.isEmpty;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Tags'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, NafiaAppBar.bodyGap, 20, 8),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: context.nc.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tags label transactions for filtering — they never change a total.',
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: isLoading
                ? const _TagsSkeleton()
                : hasError
                ? Center(
                    child: FetchErrorState(
                      onRetry: () => ref.read(tagsProvider.notifier).fetch(),
                    ),
                  )
                : tags.isEmpty
                ? _EmptyState(onCreate: () => showTagEditorSheet(context))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: context.nc.muted,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < tags.length; i++)
                              _TagListRow(
                                tag: tags[i],
                                showDivider: i < tags.length - 1,
                                onTap: () =>
                                    showTagEditorSheet(context, tag: tags[i]),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingAddButton(
        enabled: !ref.watch(isReadOnlyProvider),
        onTap: () => showTagEditorSheet(context),
      ),
    );
  }
}

class _TagListRow extends StatelessWidget {
  final Tag tag;
  final bool showDivider;
  final VoidCallback onTap;

  const _TagListRow({
    required this.tag,
    required this.showDivider,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(tag.color, NafiaColors.brand);
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tag.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: context.nc.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: context.nc.border,
          ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onCreate;
  const _EmptyState({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sell_outlined, size: 40, color: context.nc.textMuted),
            const SizedBox(height: 12),
            Text(
              'No tags yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Create a tag here, or add one straight from a transaction.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.nc.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create a tag'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagsSkeleton extends StatelessWidget {
  const _TagsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Container(
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            for (var i = 0; i < 6; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 120,
                      height: 12,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
              if (i < 5)
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: context.nc.border,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
