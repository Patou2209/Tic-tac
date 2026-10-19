import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Configuration Firebase multi-plateforme pour Tic-Tac
/// Projet : tic-tac-efc69
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDRMoI6YV9pspiegpv02gl0xeY-rxAF1q0',
    appId: '1:727888932210:web:58d490217b3784526801eb',
    messagingSenderId: '727888932210',
    projectId: 'tic-tac-efc69',
    authDomain: 'tic-tac-efc69.firebaseapp.com',
    storageBucket: 'tic-tac-efc69.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD4GqDlUD3m-pumcDIlu-fiAPo_c2fx-vk',
    appId: '1:727888932210:android:e0aa511805fa615a6801eb',
    messagingSenderId: '727888932210',
    projectId: 'tic-tac-efc69',
    storageBucket: 'tic-tac-efc69.firebasestorage.app',
  );
}
