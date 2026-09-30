// GENERATED FILE — mirrors what `flutterfire configure` would produce, hand
// -assembled from `android/app/google-services.json` and
// `ios/Runner/GoogleService-Info.plist` (both already added to the repo).
// Regenerate with `flutterfire configure` once the CLI is authenticated
// against the `nafia-io` project, or update by hand if either config
// file changes (e.g. after rotating an API key).
//
// ignore_for_file: type=lint

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web — '
        'this app has no Firebase web app registered.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD1-XAMQiOBZKSXBSo7h3Mmq2yhosURgas',
    appId: '1:1061980804792:android:e67663c0d050ed82c6c64d',
    messagingSenderId: '1061980804792',
    projectId: 'nafia-io',
    storageBucket: 'nafia-io.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBm9R9uBGs4wmvF6SQj_yIr-p0qgixu474',
    appId: '1:1061980804792:ios:190243090406781ec6c64d',
    messagingSenderId: '1061980804792',
    projectId: 'nafia-io',
    storageBucket: 'nafia-io.firebasestorage.app',
    iosBundleId: 'io.nafia',
  );
}
