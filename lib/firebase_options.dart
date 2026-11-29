// Placeholder until the app is linked to your Firebase project.
// Run `flutterfire configure` in the project folder: it replaces this file with your project's settings.
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  /// false until `flutterfire configure` generates the real file.
  static const configured = false;

  static FirebaseOptions get currentPlatform =>
      throw UnsupportedError('Firebase is not configured yet: run `flutterfire configure` in the project folder.');
}
