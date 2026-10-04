import 'package:go_router/go_router.dart';

/// The path behind the "Open Nafia" button in our emails: `https://nafia.io/open` (a Universal Link
/// on iOS, an App Link on Android) and `nafia:///open` (the custom scheme the web fallback page uses).
///
/// Flutter turns an incoming link into a route of this path. It must stay in step with three other
/// places that claim *exactly* this path: the API's `apple-app-site-association` (`AppLinkRoutes.kt`),
/// the Android intent filter in `AndroidManifest.xml`, and the Associated Domains entitlement.
const String kOpenLinkPath = '/open';

/// Where an opened link goes. The splash already owns "who is this and where should they land" —
/// signed-out → login, new account → onboarding, otherwise home — so a link must not re-implement that.
const String _kLandingPath = '/splash';

/// Registered in the app's router and in this route's own test, so the two cannot drift.
GoRoute openLinkRoute() =>
    GoRoute(path: kOpenLinkPath, redirect: (context, state) => _kLandingPath);
