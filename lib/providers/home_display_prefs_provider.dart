import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/home_stat_visibility_pref.dart';

/// Which optional Home-hero stat chips are shown. Income and Spent are
/// always shown; only Sadaqah and Debt are toggleable from the quick
/// settings sheet (`widgets/home/quick_settings_sheet.dart`).
class HomeStatVisibility {
  final bool showSadaqah;
  final bool showDebt;

  const HomeStatVisibility({required this.showSadaqah, required this.showDebt});

  HomeStatVisibility copyWith({bool? showSadaqah, bool? showDebt}) =>
      HomeStatVisibility(
        showSadaqah: showSadaqah ?? this.showSadaqah,
        showDebt: showDebt ?? this.showDebt,
      );
}

/// Riverpod-reactive wrapper over [HomeStatVisibilityPref]. The pref itself
/// is primed synchronously before first paint (see main.dart), so [build]
/// can read it directly with no loading state — this class exists only so a
/// change to it rebuilds the Home header immediately, the same role
/// [ThemeNotifier] plays over the secure-storage-backed theme choice.
class HomeDisplayPrefsNotifier extends Notifier<HomeStatVisibility> {
  @override
  HomeStatVisibility build() => HomeStatVisibility(
    showSadaqah: HomeStatVisibilityPref.showSadaqah,
    showDebt: HomeStatVisibilityPref.showDebt,
  );

  Future<void> setShowSadaqah(bool value) async {
    state = state.copyWith(showSadaqah: value);
    await HomeStatVisibilityPref.setShowSadaqah(value);
  }

  Future<void> setShowDebt(bool value) async {
    state = state.copyWith(showDebt: value);
    await HomeStatVisibilityPref.setShowDebt(value);
  }
}

final homeDisplayPrefsProvider =
    NotifierProvider<HomeDisplayPrefsNotifier, HomeStatVisibility>(
      HomeDisplayPrefsNotifier.new,
    );
