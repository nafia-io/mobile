import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/notification_preferences.dart';
import '../services/api_service.dart';
import '../services/push/push_service.dart';

class PushSettingsState {
  final NotificationPreferences preferences;
  final NotificationPermissionResult permission;
  final bool isLoading;
  final bool isSaving;
  final String? error;

  const PushSettingsState({
    required this.preferences,
    required this.permission,
    required this.isLoading,
    this.isSaving = false,
    this.error,
  });

  factory PushSettingsState.initial() => const PushSettingsState(
    preferences: NotificationPreferences(),
    permission: NotificationPermissionResult.notDetermined,
    isLoading: true,
  );

  PushSettingsState copyWith({
    NotificationPreferences? preferences,
    NotificationPermissionResult? permission,
    bool? isLoading,
    bool? isSaving,
    String? error,
  }) => PushSettingsState(
    preferences: preferences ?? this.preferences,
    permission: permission ?? this.permission,
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    error: error,
  );
}

/// The server's stored flag has no idea whether the OS was ever actually
/// asked — it defaults to enabled regardless. This reconciles the two: if
/// permission isn't granted, the effective preference is off no matter what
/// [server] says. Pure and standalone (no widget, no mocking) specifically
/// so it's unit-testable on its own — this is the one thing standing
/// between a user who dismissed the priming sheet without tapping Enable
/// and a switch that claims "on" with zero actual delivery capability.
NotificationPreferences reconcilePreferences(
  NotificationPreferences server,
  NotificationPermissionResult permission,
) => permission == NotificationPermissionResult.granted
    ? server
    : server.copyWith(notificationsEnabled: false);

/// Demand-driven, like `rulesProvider` — the Notification Settings screen is
/// only ever opened with connectivity available, so there's no offline-cache
/// case worth a `ConfigStore` namespace for v1 (see `auth_provider.dart`'s
/// `_configNamespaces` doc comment, which already anticipates one later).
class PushSettingsNotifier extends Notifier<PushSettingsState> {
  @override
  PushSettingsState build() {
    Future.microtask(fetch);
    return PushSettingsState.initial();
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final permission = await PushService.currentStatus();
      final preferences = await ApiService.fetchNotificationPreferences();
      state = state.copyWith(
        preferences: reconcilePreferences(preferences, permission),
        permission: permission,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Turns the master switch off — a real unregister, not just a pref flag:
  /// the device row is deleted server-side and the FCM token is invalidated
  /// locally, so the account genuinely stops being sent to, and the app
  /// stops being woken for pushes it would only discard. See
  /// `PushService.unregisterCurrentDevice`.
  ///
  /// Flips [PushSettingsState.preferences] immediately so the switch moves
  /// the instant it's tapped, rather than waiting on the network round
  /// trip — rolled back to [previous] if the save actually fails. This
  /// keeps running and correctly resolves (updating the shared,
  /// non-autoDispose provider state) even if the screen that triggered it
  /// has since been popped; only the error toast needs a `mounted` guard,
  /// which the screen already has.
  Future<void> disableAll() async {
    final previous = state.preferences;
    final optimistic = previous.copyWith(notificationsEnabled: false);
    state = state.copyWith(preferences: optimistic, isSaving: true, error: null);
    try {
      await PushService.unregisterCurrentDevice();
      await ApiService.updateNotificationPreferences(optimistic);
      state = state.copyWith(isSaving: false);
    } catch (e) {
      state = state.copyWith(preferences: previous, isSaving: false, error: e.toString());
      rethrow;
    }
  }

  /// Turns the master switch back on.
  ///
  /// Flips [PushSettingsState.preferences] immediately, same as
  /// [disableAll] — including before the OS permission prompt (if any) has
  /// even resolved. If the OS ultimately declines, or the save otherwise
  /// fails, this rolls back to [previous] and updates
  /// [PushSettingsState.permission] so the screen reflects what actually
  /// happened rather than pretending the change took effect.
  ///
  /// Requesting permission here (rather than only ever showing "on" once
  /// already granted) is deliberate: a user who dismissed the priming sheet
  /// without tapping Enable is still `notDetermined`, and this is a
  /// deliberate Settings action — a legitimate place to spend the OS's
  /// one-time prompt if it hasn't been spent yet, matching how the priming
  /// sheet's own Enable button works.
  Future<void> enableAll() async {
    final previous = state.preferences;
    state = state.copyWith(
      preferences: previous.copyWith(notificationsEnabled: true),
      isSaving: true,
      error: null,
    );
    try {
      var permission = state.permission;
      if (permission == NotificationPermissionResult.notDetermined) {
        permission = await PushService.requestPermission();
      } else {
        permission = await PushService.currentStatus();
      }
      if (permission != NotificationPermissionResult.granted) {
        // The OS said no (or already had) — nothing was actually enabled.
        // Not an error to surface as a toast: the permission-denied banner
        // (driven by this same permission value) already explains what to
        // do, and retrying the toggle wouldn't accomplish anything the
        // banner's "Open Settings" doesn't already cover.
        state = state.copyWith(preferences: previous, permission: permission, isSaving: false);
        return;
      }
      final updated = previous.copyWith(notificationsEnabled: true);
      await ApiService.updateNotificationPreferences(updated);
      await PushService.registerIfAlreadyPermitted();
      state = state.copyWith(preferences: updated, permission: permission, isSaving: false);
    } catch (e) {
      state = state.copyWith(preferences: previous, isSaving: false, error: e.toString());
      rethrow;
    }
  }

  Future<void> setTopic(NotificationTopic topic, bool enabled) async {
    final previous = state.preferences;
    final updated = previous.withTopic(topic, enabled);
    state = state.copyWith(preferences: updated, isSaving: true, error: null);
    try {
      await ApiService.updateNotificationPreferences(updated);
      state = state.copyWith(isSaving: false);
    } catch (e) {
      // Roll back the optimistic update so the switch doesn't lie about
      // what's actually saved server-side.
      state = state.copyWith(preferences: previous, isSaving: false, error: e.toString());
      rethrow;
    }
  }
}

final pushSettingsProvider = NotifierProvider<PushSettingsNotifier, PushSettingsState>(
  () => PushSettingsNotifier(),
);
