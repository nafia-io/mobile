import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../screens/delete_account_screen.dart';
import '../screens/donor_details_screen.dart';
import '../screens/tax_receipts_screen.dart';
import '../screens/accounts_screen.dart';
import '../screens/budget_screen.dart';
import '../screens/categories_screen.dart';
import '../screens/subcategories_screen.dart';
import '../screens/category_editor_screen.dart';
import '../screens/deen_screen.dart';
import '../screens/reports_screen.dart';
import '../screens/masjid_selection_screen.dart';
import '../screens/roundups_screen.dart';
import '../screens/round_up_setup_screen.dart';
import '../screens/recurring_detail_screen.dart';
import '../screens/recurring_screen.dart';
import '../screens/rule_editor_screen.dart';
import '../screens/rules_screen.dart';
import '../screens/tags_screen.dart';
import '../screens/home_screen.dart';
import '../screens/login_screen.dart';
import '../screens/onboarding_screen.dart';
import '../providers/onboarding_flow.dart';
import '../screens/settings_screen.dart';
import '../screens/subscription_screen.dart';
import '../screens/payment_methods_screen.dart';
import '../screens/notification_settings_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/wallet_screen.dart';
import '../screens/zakat_screen.dart';
import '../models/goal.dart' show GoalType;
import '../screens/goal_create_screen.dart';
import '../screens/goals_screen.dart';
import '../screens/goal_detail_screen.dart';
import '../screens/review_screen.dart';
import '../screens/splash_screen.dart';
import '../services/auth_service.dart';
import '../widgets/navigation/scaffold_with_nav_bar.dart';
import '../widgets/navigation/swipeable_branch_container.dart';
import 'open_link.dart';
import 'snackbar_clearing_navigator_observer.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

final goRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  observers: [SnackBarClearingNavigatorObserver()],
  initialLocation: '/splash',
  redirect: (context, state) async {
    final loc = state.matchedLocation;
    if (loc == '/splash') return null; // splash manages its own navigation
    if (loc == '/onboarding') return null; // reachable regardless of auth state
    final hasToken = await AuthService.getToken() != null;
    if (!hasToken && loc != '/login') return '/login';
    if (hasToken && loc == '/login') return '/home';
    return null;
  },
  routes: [
    GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
    // https://nafia.io/open — the "Open Nafia" button in our emails. See open_link.dart.
    openLinkRoute(),
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => OnboardingScreen(
        initialStep: switch (state.uri.queryParameters['step']) {
          'paywall' => OnboardingStep.paywall,
          'accounts' => OnboardingStep.accounts,
          _ => OnboardingStep.tour,
        },
      ),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => LoginScreen(
        initialMode: state.uri.queryParameters['mode'] == 'register'
            ? AuthMode.register
            : AuthMode.signIn,
      ),
    ),
    StatefulShellRoute(
      builder: (context, state, navigationShell) {
        return ScaffoldWithNavBar(navigationShell: navigationShell);
      },
      navigatorContainerBuilder: (context, navigationShell, children) {
        return SwipeableBranchContainer(
          navigationShell: navigationShell,
          children: children,
        );
      },
      branches: [
        StatefulShellBranch(
          navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'homeNav'),
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const HomeScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'walletNav'),
          routes: [
            GoRoute(
              path: '/wallet',
              builder: (context, state) => const WalletScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'insightsNav'),
          routes: [
            GoRoute(
              path: '/insights',
              builder: (context, state) => const ReportsScreen(),
              routes: [
                GoRoute(
                  path: 'zakat',
                  parentNavigatorKey: _rootNavigatorKey,
                  builder: (context, state) => const ZakatScreen(),
                ),
                GoRoute(
                  path: 'round-ups',
                  parentNavigatorKey: _rootNavigatorKey,
                  builder: (context, state) => const RoundUpsScreen(),
                  routes: [
                    GoRoute(
                      path: 'configure',
                      parentNavigatorKey: _rootNavigatorKey,
                      builder: (context, state) => RoundUpSetupScreen(
                        initialStep: int.tryParse(state.uri.queryParameters['step'] ?? '') ?? 0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'deenNav'),
          routes: [
            GoRoute(
              path: '/deen',
              builder: (context, state) => const DeenScreen(),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/accounts',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AccountsScreen(),
    ),
    GoRoute(
      path: '/donate/masjid',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const MasjidSelectionScreen(),
    ),
    GoRoute(
      path: '/settings',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/settings/subscription',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const SubscriptionScreen(),
    ),
    GoRoute(
      path: '/settings/delete-account',
      parentNavigatorKey: _rootNavigatorKey,
      // Full screen, presented like a sheet (slides up, closes with ✕): a
      // decision of its own, not another page in Profile.
      pageBuilder: (context, state) => const MaterialPage(
        fullscreenDialog: true,
        child: DeleteAccountScreen(),
      ),
    ),
    GoRoute(
      path: '/donor-details',
      parentNavigatorKey: _rootNavigatorKey,
      // The legal name and address a tax receipt carries: a question of its own that gives pop
      // back to (true once saved), so it slides up like the delete flow rather than pushing sideways.
      pageBuilder: (context, state) => const MaterialPage(
        fullscreenDialog: true,
        child: DonorDetailsScreen(),
      ),
    ),
    GoRoute(
      path: '/tax-receipts',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const TaxReceiptsScreen(),
    ),
    GoRoute(
      path: '/settings/payment-methods',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const PaymentMethodsScreen(),
    ),
    GoRoute(
      path: '/notifications',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/review',
      parentNavigatorKey: _rootNavigatorKey,
      // Slides up like a sheet: it is a pass over new things, not a place.
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const ReviewScreen(),
        // Without this, the page underneath (wherever Review was opened
        // from) still runs its own default iOS "reveal" parallax on pop —
        // sliding back in from the left, which reads as Review closing
        // sideways even though its own transitionsBuilder is a pure
        // vertical slide. `fullscreenDialog: true` is what Cupertino's
        // PageTransitionsBuilder checks to suppress that on the route
        // below (see CupertinoRouteTransitionMixin in the Flutter SDK).
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        transitionsBuilder: (context, animation, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
          child: child,
        ),
      ),
    ),
    GoRoute(
      path: '/notification-settings',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const NotificationSettingsScreen(),
    ),
    GoRoute(
      path: '/goals',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => GoalsScreen(
        autoOpenAddSheet: state.uri.queryParameters['action'] == 'add',
      ),
      routes: [
        // Before ':id', or "new" would be read as a goal id.
        GoRoute(
          path: 'new',
          parentNavigatorKey: _rootNavigatorKey,
          pageBuilder: (context, state) => MaterialPage(
            fullscreenDialog: true,
            child: GoalCreateScreen(
              amanahId: state.uri.queryParameters['amanahId'],
              initialType: state.uri.queryParameters['type'] == 'paydown'
                  ? GoalType.paydown
                  : null,
            ),
          ),
        ),
        GoRoute(
          path: ':id',
          parentNavigatorKey: _rootNavigatorKey,
          builder: (context, state) =>
              GoalDetailScreen(goalId: state.pathParameters['id']!),
        ),
      ],
    ),
    GoRoute(
      path: '/budget',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => BudgetScreen(
        autoOpenAddSheet: state.uri.queryParameters['action'] == 'add',
      ),
    ),
    GoRoute(
      path: '/recurring',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const RecurringScreen(),
      routes: [
        GoRoute(
          path: ':streamId',
          parentNavigatorKey: _rootNavigatorKey,
          builder: (context, state) => RecurringDetailScreen(
            streamId: state.pathParameters['streamId']!,
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/categories',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const CategoriesScreen(),
      routes: [
        GoRoute(
          path: 'new',
          parentNavigatorKey: _rootNavigatorKey,
          builder: (context, state) => CategoryEditorScreen(
            initialName: state.uri.queryParameters['name'],
          ),
        ),
        // Before ':id' — otherwise 'subcategories' is captured as a category id.
        GoRoute(
          path: 'subcategories',
          parentNavigatorKey: _rootNavigatorKey,
          builder: (context, state) => const SubcategoriesScreen(),
        ),
        GoRoute(
          path: ':id',
          parentNavigatorKey: _rootNavigatorKey,
          builder: (context, state) =>
              CategoryEditorScreen(categoryId: state.pathParameters['id']!),
          routes: [
            GoRoute(
              path: 'subcategories',
              parentNavigatorKey: _rootNavigatorKey,
              builder: (context, state) =>
                  SubcategoriesScreen(categoryId: state.pathParameters['id']!),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/rules',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const RulesScreen(),
      routes: [
        GoRoute(
          path: 'new',
          parentNavigatorKey: _rootNavigatorKey,
          builder: (context, state) => const RuleEditorScreen(),
        ),
        GoRoute(
          path: ':id',
          parentNavigatorKey: _rootNavigatorKey,
          builder: (context, state) =>
              RuleEditorScreen(ruleId: state.pathParameters['id']!),
        ),
      ],
    ),
    GoRoute(
      path: '/tags',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const TagsScreen(),
    ),
  ],
);
