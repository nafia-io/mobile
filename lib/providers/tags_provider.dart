import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/tag.dart';
import '../services/api_service.dart';

class TagsState {
  final List<Tag> tags;
  final bool isLoading;
  final String? error;

  const TagsState({this.tags = const [], this.isLoading = false, this.error});

  factory TagsState.initial() => const TagsState();

  TagsState copyWith({List<Tag>? tags, bool? isLoading, String? error, bool clearError = false}) => TagsState(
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
}

/// Demand-driven like `rulesProvider`: auto-fetches on first watch, and is not
/// backed by `ConfigStore`. Editing a tag (or a rule that references one)
/// always needs connectivity, and tags are created/renamed from several
/// surfaces and read together with rules, so a separate offline-cache
/// namespace isn't worth the plumbing.
class TagsNotifier extends Notifier<TagsState> {
  bool _started = false;

  @override
  TagsState build() {
    if (!_started) {
      _started = true;
      Future.microtask(fetch);
    }
    return TagsState.initial();
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      state = state.copyWith(tags: await ApiService.fetchTags(), isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<Tag> create({required String name, String? color}) async {
    final created = await ApiService.createTag(name: name, color: color);
    await fetch();
    return created;
  }

  Future<void> update(String id, {String? name, String? color}) async {
    await ApiService.updateTag(id, name: name, color: color);
    await fetch();
  }

  /// Server-side this also strips the tag from every transaction and from any
  /// rule that applied it, so the whole list is refetched rather than patched.
  Future<void> delete(String id) async {
    await ApiService.deleteTag(id);
    await fetch();
  }
}

final tagsProvider = NotifierProvider<TagsNotifier, TagsState>(TagsNotifier.new);
