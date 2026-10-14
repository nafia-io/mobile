import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'data_refresh.dart';
import '../services/api_service.dart';

/// Polls GET /categorization/status while a category/mapping edit's re-apply
/// may still be running in the background (small edits run inline and never
/// show up here as pending/running — see CategorizationJobQueue.tryRunInline
/// server-side). Call [checkNow] right after making an edit that could have
/// enqueued a job; this notifier then polls on its own until it's done.
class CategorizationStatusNotifier extends Notifier<CategorizationStatus?> {
  Timer? _pollTimer;
  static const _pollInterval = Duration(seconds: 4);

  @override
  CategorizationStatus? build() {
    ref.onDispose(() => _pollTimer?.cancel());
    return null;
  }

  Future<void> checkNow() async {
    try {
      final status = await CategoriesApi.fetchCategorizationStatus();
      state = status;
      if (status.isActive) {
        _schedulePoll();
      } else {
        _pollTimer?.cancel();
        // checkNow() is documented to only ever be called right after an
        // edit that could have changed materialized data (or by our own
        // poll timer, which only runs while status was active) — so
        // observing idle here always means "refresh," not just on a literal
        // active->idle transition. A small edit's re-apply already runs
        // inline and finishes before this very request goes out, so there's
        // no transition to observe for the common case — only for the rare
        // large edit that actually queued a background run.
        await refreshAfterDataChange(ref);
      }
    } catch (_) {
      // A failed status check isn't worth surfacing — just stop polling for
      // now; the next edit's checkNow() call will try again.
      _pollTimer?.cancel();
    }
  }

  void _schedulePoll() {
    _pollTimer?.cancel();
    _pollTimer = Timer(_pollInterval, checkNow);
  }

  /// Dismisses a failed job's banner without waiting for a new edit — the
  /// user has seen the error and doesn't need it to linger.
  void dismiss() {
    _pollTimer?.cancel();
    state = null;
  }
}

final categorizationStatusProvider =
    NotifierProvider<CategorizationStatusNotifier, CategorizationStatus?>(
      () => CategorizationStatusNotifier(),
    );
