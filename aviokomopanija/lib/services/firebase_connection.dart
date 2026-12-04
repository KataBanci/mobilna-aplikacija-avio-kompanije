import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

class FirebaseConnection {
  static FirebaseApp? _app;
  static FirebaseAuth get auth => FirebaseAuth.instanceFor(app: _app!);
  static FirebaseFirestore get firestore =>
      FirebaseFirestore.instanceFor(app: _app!);

  static Future<void> initialize() async {
    if (_app != null) return;
    const emulator = String.fromEnvironment('AIRVISTA_FIREBASE_EMULATOR');
    if (emulator.isEmpty) {
      _app = await Firebase.initializeApp(
        options: kIsWeb ? DefaultFirebaseOptions.currentPlatform : null,
      );
      return;
    }
    final app = await Firebase.initializeApp(demoProjectId: 'demo-airvista');
    FirebaseFirestore.instanceFor(app: app)
        .useFirestoreEmulator(emulator, 8080);
    await FirebaseAuth.instanceFor(app: app).useAuthEmulator(emulator, 9099);
    _app = app;
  }
}
