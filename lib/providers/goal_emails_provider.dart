import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/api_service.dart';

/// Whether the optional goal emails (the monthly summary) are on; on until the user says otherwise.
class GoalEmailsNotifier extends AsyncNotifier<bool> {
  @visibleForTesting
  static Future<bool> Function() fetchApi = ApiService.fetchGoalEmailsEnabled;
  @visibleForTesting
  static Future<bool> Function(bool) setApi = ApiService.setGoalEmailsEnabled;

  @override
  Future<bool> build() => fetchApi();

  /// Optimistic; goes back and returns false when the server refuses.
  Future<bool> set(bool enabled) async {
    final previous = state;
    state = AsyncData(enabled);
    try {
      state = AsyncData(await setApi(enabled));
      return true;
    } catch (_) {
      state = previous;
      return false;
    }
  }
}

final goalEmailsProvider = AsyncNotifierProvider<GoalEmailsNotifier, bool>(GoalEmailsNotifier.new);
