import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import '../config/app_config.dart';

/// Ensures [GoogleSignIn.instance] is initialized exactly once for the whole
/// app. The package requires `initialize()` to complete before *any* other
/// method is called on the instance — including `signOut()` — or behaviour
/// is undefined; that included an unpredictable multi-second delay when
/// `logout()` called `signOut()` on an instance that had never been
/// initialized (e.g. a session restored from a stored token, which never
/// visits the login screen this app run).
///
/// Shared (rather than duplicated in the login screen and the auth
/// provider) so both call sites are guaranteed to await the same in-flight
/// initialization instead of racing two `initialize()` calls.
abstract final class GoogleSignInService {
  static Future<void>? _initialization;

  static Future<void> ensureInitialized() {
    return _initialization ??= GoogleSignIn.instance.initialize(
      serverClientId: Platform.isAndroid ? AppConfig.googleWebClientId : null,
    );
  }
}
