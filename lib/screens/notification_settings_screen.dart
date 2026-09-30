import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/notification_preferences.dart';
import '../models/review.dart';
import '../providers/push_provider.dart';
import '../providers/review_provider.dart';
import '../services/push/push_service.dart';
import '../widgets/fetch_error.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/switch_row.dart';
import '../widgets/top_toast.dart';

/// Settings → Notifications. Reached from the dead row in `settings_screen.dart`.
///
/// Structure: a permission-denied banner (when the OS permission isn't
/// granted) above everything else, then a master "Allow notifications"
/// switch, then one switch per topic below a divider. Turning the master
/// switch off does a real unregister (see `PushSettingsNotifier.disableAll`)
/// rather than just flipping a stored flag.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The OS permission can only change while this screen is backgrounded —
  // via Settings, reached through the permission-denied banner's "Open
  // Settings" button — never while the app itself is foregrounded. Re-check
  // on every resume so coming back from Settings reflects the change
  // immediately, instead of showing stale "off" until the user leaves and
  // re-enters this screen. Deliberately `recheckPermission`, not `fetch` —
  // nothing server-side can have changed just from minimizing the app, so
  // there's no reason to hit the preferences endpoint on every resume too.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(pushSettingsProvider.notifier).recheckPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pushSettingsProvider);
    final notifier = ref.read(pushSettingsProvider.notifier);

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Notifications'),
      body: state.isLoading
          ? const _NotificationSettingsSkeleton()
          : state.error != null
          ? Center(child: FetchErrorState(onRetry: () => notifier.fetch()))
          : _NotificationSettingsBody(state: state, notifier: notifier),
    );
  }
}

class _NotificationSettingsBody extends ConsumerWidget {
  final PushSettingsState state;
  final PushSettingsNotifier notifier;

  const _NotificationSettingsBody({
    required this.state,
    required this.notifier,
  });

  bool get _osPermissionDenied =>
      state.permission == NotificationPermissionResult.denied;

  bool get _osPermissionNotDetermined =>
      state.permission == NotificationPermissionResult.notDetermined;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Reads straight off the preference — PushSettingsNotifier is
    // responsible for keeping it truthful: fetch() reconciles it against
    // real OS permission on load, and enableAll()/disableAll() flip it
    // optimistically then roll back on failure. Re-deriving it here from
    // `permission == granted` as well would fight those optimistic
    // updates — the switch would refuse to show "on" while a permission
    // request is still in flight, undoing the whole point of flipping
    // immediately.
    final masterOn = state.preferences.notificationsEnabled;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        if (_osPermissionDenied) ...[
          _PermissionDeniedBanner(),
          const SizedBox(height: 16),
        ],
        SwitchRow(
          title: 'Allow notifications',
          subtitle: _osPermissionNotDetermined
              ? "You'll be asked to allow notifications"
              : 'Turn off to stop all notifications and remove this device',
          value: masterOn,
          enabled: !_osPermissionDenied && !state.isSaving,
          onChanged: _osPermissionDenied || state.isSaving
              ? (_) {}
              : (enabled) => _toggleMaster(context, enabled),
        ),
        const SizedBox(height: 20),
        Text(
          'NOTIFY ME ABOUT',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: context.nc.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        for (final topic in NotificationTopic.values) ...[
          SwitchRow(
            title: topic.label,
            subtitle: topic.subtitle,
            value: state.preferences.allows(topic),
            enabled: masterOn && !state.isSaving,
            onChanged: !masterOn || state.isSaving
                ? (_) {}
                : (enabled) => _toggleTopic(context, topic, enabled),
          ),
          const SizedBox(height: 10),
        ],
        // Not a `NotificationTopic` — this drives `reviewModeProvider`
        // directly rather than a push-topic preference, since it gates the
        // in-app review deck and home card too, not just a push category
        // (see api/CLAUDE.md's `ReviewMode`). It still reads as one more row
        // in this list because that's the whole point of moving it here:
        // "should new transactions ask for a look" belongs beside "should
        // I hear about them" instead of buried in its own Settings screen.
        SwitchRow(
          title: 'Transaction review',
          subtitle: 'Swipe through new transactions to confirm or fix them',
          value: ref.watch(reviewModeProvider).isOn,
          enabled: masterOn && !state.isSaving,
          onChanged: !masterOn || state.isSaving
              ? (_) {}
              : (enabled) => _toggleReview(context, ref, enabled),
        ),
      ],
    );
  }

  /// Turning it on always asks for [ReviewMode.all] — "review lands in the
  /// deck" is the whole feature this switch is for; the finer "only what my
  /// rules flag" mode still exists server-side (a rule's own "Flag for
  /// review" action reaches it independently) but has no separate picker
  /// here any more. Turning it off — like every other row here — takes
  /// [ReviewMode.off], which already means "no push, no home card, no
  /// deck" (see `TransactionReviewService`), so this one switch genuinely
  /// covers both halves the row's subtitle implies.
  Future<void> _toggleReview(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    final ok = await ref
        .read(reviewModeProvider.notifier)
        .set(enabled ? ReviewMode.all : ReviewMode.off);
    if (!ok && context.mounted) {
      showTopToast(
        context,
        message: "Couldn't save that change. Please try again.",
      );
    }
  }

  Future<void> _toggleMaster(BuildContext context, bool enabled) async {
    try {
      if (enabled) {
        await notifier.enableAll();
      } else {
        await notifier.disableAll();
      }
    } catch (_) {
      if (context.mounted) {
        showTopToast(
          context,
          message: "Couldn't update notifications. Please try again.",
        );
      }
    }
  }

  Future<void> _toggleTopic(
    BuildContext context,
    NotificationTopic topic,
    bool enabled,
  ) async {
    try {
      await notifier.setTopic(topic, enabled);
    } catch (_) {
      if (context.mounted) {
        showTopToast(
          context,
          message: "Couldn't save that change. Please try again.",
        );
      }
    }
  }
}

class _PermissionDeniedBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_off_outlined,
                size: 18,
                color: context.nc.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Notifications are off in system settings',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Turn them on in your device settings to receive alerts from Nafia.',
            style: TextStyle(
              fontSize: 12,
              color: context.nc.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: PushService.openSystemSettings,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(64, 44),
              foregroundColor: NafiaColors.brand,
              side: const BorderSide(color: NafiaColors.brand),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Open Settings',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationSettingsSkeleton extends StatefulWidget {
  const _NotificationSettingsSkeleton();

  @override
  State<_NotificationSettingsSkeleton> createState() =>
      _NotificationSettingsSkeletonState();
}

class _NotificationSettingsSkeletonState
    extends State<_NotificationSettingsSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final opacity = 0.35 + (_controller.value * 0.4);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            child: Opacity(
              opacity: opacity,
              child: Column(
                children: List.generate(
                  6,
                  (i) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
