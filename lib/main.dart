import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/license/trusted_clock.dart';
import 'firebase_options.dart'; // replaced by: flutterfire configure

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (defaultTargetPlatform == TargetPlatform.windows && DefaultFirebaseOptions.windowsAppId.contains('PASTE')) {
    runApp(const _SetupRequired('نسخة الويندوز محتاجة appId لتطبيق Web في Firebase (lib/firebase_options.dart → windowsAppId).'));
    return;
  }
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    runApp(_SetupRequired('$e'));
    return;
  }
  _activateAppCheck();
  // Offline-first: every read/write works without network and syncs when it returns.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    // bounded so the app does not keep growing on the device; older cached data is evicted first
    cacheSizeBytes: 400 * 1024 * 1024,
  );
  await TrustedClock.init();
  runApp(const ProviderScope(child: AerqonApp()));
}

/// Shown instead of crashing when the app has not been linked to a Firebase project yet.
class _SetupRequired extends StatelessWidget {
  const _SetupRequired(this.error);
  final String error;
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, fontFamily: 'Cairo', colorSchemeSeed: const Color(0xFF1E3A5F)),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.cloud_off_rounded, size: 56, color: Color(0xFFD97706)),
                    const SizedBox(height: 12),
                    const Text('التطبيق غير مربوط بقاعدة البيانات بعد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    const Text(
                      'اربط التطبيق بمشروع Firebase الخاص بالشركة مرة واحدة، من فولدر المشروع:\n\n'
                      '1) npm install -g firebase-tools\n'
                      '2) firebase login\n'
                      '3) dart pub global activate flutterfire_cli\n'
                      '4) flutterfire configure\n'
                      '5) firebase deploy --only firestore:rules,firestore:indexes,storage\n\n'
                      'ثم أعد تشغيل التطبيق.',
                      style: TextStyle(height: 1.7),
                    ),
                    const SizedBox(height: 12),
                    SelectableText(error, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// App Check: only the real AERQON app (signed Android build / genuine iPhone) can call the database,
/// so a copied API key or a script cannot read or flood it. Not available on Windows / web builds here.
/// Enforcement is switched on in the Firebase console once all users have updated.
void _activateAppCheck() {
  if (kIsWeb || !(defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) return;
  FirebaseAppCheck.instance
      .activate(
        androidProvider: kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
        appleProvider: kDebugMode ? AppleProvider.debug : AppleProvider.appAttestWithDeviceCheckFallback,
      )
      .catchError((Object e) => debugPrint('App Check: $e'));
}
