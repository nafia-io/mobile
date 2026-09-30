import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'categories_provider.dart';
import '../models/tag.dart';
import '../services/api_service.dart';

class TagsState {
  final List<Tag> tags;
  final bool isLoading;
  final String? error;

  const TagsState({this.tags = const [], this.isLoading = false, this.error});

  factory TagsState.initial() => const TagsState();

  TagsState copyWith({
    List<Tag>? tags,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) => TagsState(
    tags: tags ?? this.tags,
    isLoading: isLoading ?? this.isLoading,
    error: clearError ? null : (error ?? this.error),
  );

  Tag? byId(String id) => tags.where((t) => t.id == id).firstOrNull;

  /// Names for a set of ids, in the tag list's own order rather than the
  /// order the ids happened to arrive in — so a transaction's chips don't
  /// reshuffle between renders.
  List<Tag> resolve(Iterable<String> ids) {
    final wanted = ids.toSet();
    return tags.where((t) => wanted.contains(t.id)).toList();
  }

  /// The ids in [ids] that this state cannot name.
  ///
  /// Never silently dropped: the transaction list carries tag *ids*, which are
  /// authoritative, while names and colours live here — so an id we can't
  /// resolve means "the config hasn't landed yet", not "this transaction has
  /// no tag". Rendering nothing for it would make a tagged transaction look
  /// untagged, which is invisible data loss. Callers draw a neutral
  /// placeholder instead, the same way an unrecognised category icon slug
  /// falls back to a default glyph rather than rendering blank.
  List<String> unresolved(Iterable<String> ids) =>
      ids.where((id) => byId(id) == null).toList();
}

/// A **read-through facade** over the `categories` config namespace, which is
/// where tags actually live — see [CategoriesState.tags].
///
/// This used to hold its own uncached list, fetched on first watch. It is
/// cache-backed now because the transaction list renders tag colours on every
/// row: a demand-driven fetch meant the Wallet's first frame after a cold
/// start had ids it could not name. Reading through the versioned cache means
/// a tag's colour is on screen in the first frame, offline included, and
/// refetches only when the server's version says it changed.
///
/// It deliberately owns **no** ConfigStore write of its own. That entry holds
/// categories, subcategories and tags under one version, so a second writer
/// would clobber whichever arrays it didn't happen to know about.
/// [CategoriesNotifier] is the single writer; every mutation here delegates to
/// it and lets the refreshed cache flow back through [build].
class TagsNotifier extends Notifier<TagsState> {
  @override
  TagsState build() {
    final config = ref.watch(categoriesConfigProvider);
    return TagsState(
      tags: config.tags,
      isLoading: config.isLoading,
      error: config.error,
    );
  }

  /// The Tags screen's Retry. Delegates to the one notifier allowed to write
  /// the namespace; this state follows from `build` watching it.
  Future<void> fetch() =>
      ref.read(categoriesConfigProvider.notifier).retryLoad();

  Future<Tag> create({required String name, String? color}) async {
    final created = await ApiService.createTag(name: name, color: color);
    await ref.read(categoriesConfigProvider.notifier).refreshFromServer();
    return created;
  }

  Future<void> update(String id, {String? name, String? color}) async {
    await ApiService.updateTag(id, name: name, color: color);
    await ref.read(categoriesConfigProvider.notifier).refreshFromServer();
  }

  /// Server-side this also strips the tag from every transaction and from any
  /// rule that applied it, so the whole namespace is refetched rather than
  /// patched — and the transaction list stops carrying the id on its next
  /// fetch, so nothing is left pointing at a tag that no longer exists.
  Future<void> delete(String id) async {
    await ApiService.deleteTag(id);
    await ref.read(categoriesConfigProvider.notifier).refreshFromServer();
  }
}

final tagsProvider = NotifierProvider<TagsNotifier, TagsState>(
  TagsNotifier.new,
);
