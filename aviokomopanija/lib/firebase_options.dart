import 'package:firebase_core/firebase_core.dart';

// FlutterFire CLI can replace this file with options for the registered apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    const apiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
    const appId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
    const senderId = String.fromEnvironment('FIREBASE_WEB_SENDER_ID');
    if (apiKey.isEmpty || appId.isEmpty || senderId.isEmpty) {
      throw StateError('Firebase konfiguracija za veb nije uneta.');
    }
    return const FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: senderId,
      projectId: 'aviokompanija-df04e',
      authDomain: 'aviokompanija-df04e.firebaseapp.com',
    );
  }
}
