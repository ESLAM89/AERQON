// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static const bool configured = true;

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web - '
        'you can reconfigure this by running the FlutterFire CLI again.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDZhyGMOrlcRYhgyfui9UImA7c7-2qVYTs',
    appId: '1:592165278599:android:38831c3a83051946057922',
    messagingSenderId: '592165278599',
    projectId: 'aerqon-app',
    storageBucket: 'aerqon-app.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyANwBX0EGZhJ5bgi-4UcI3n6qZMpxFvcLw',
    appId: '1:592165278599:ios:e650f65f1399f6c0057922',
    messagingSenderId: '592165278599',
    projectId: 'aerqon-app',
    storageBucket: 'aerqon-app.firebasestorage.app',
    iosBundleId: 'com.aerqon.aerqon',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyANwBX0EGZhJ5bgi-4UcI3n6qZMpxFvcLw',
    appId: '1:592165278599:ios:e650f65f1399f6c0057922',
    messagingSenderId: '592165278599',
    projectId: 'aerqon-app',
    storageBucket: 'aerqon-app.firebasestorage.app',
    iosBundleId: 'com.aerqon.aerqon',
  );

  /// Windows uses a Firebase *Web* app. Firebase console > Project settings > Your apps > Add app > Web (</>),
  /// name it "AERQON Windows", then copy its apiKey and appId (looks like 1:592165278599:web:xxxxxxxx) into the two lines below.
  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: windowsApiKey,
    appId: windowsAppId,
    messagingSenderId: '592165278599',
    projectId: 'aerqon-app',
    authDomain: 'aerqon-app.firebaseapp.com',
    storageBucket: 'aerqon-app.firebasestorage.app',
  );
  static const windowsApiKey = 'PASTE_WEB_API_KEY';
  static const windowsAppId = '1:592165278599:web:PASTE_WEB_APP_ID';
}
