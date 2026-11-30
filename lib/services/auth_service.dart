import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'notifications_service.dart';

/// Service d'authentification Firebase pour Tic-Tac.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  User? get currentUser => _auth.currentUser;
  bool get isLoggedIn => _auth.currentUser != null;
  Stream<User?> get authState => _auth.authStateChanges();

  // ─── Connexion par numéro de téléphone (SMS) ────────────────────────

  String? _verificationId;
  int? _resendToken;
  ConfirmationResult? _webConfirmation;

  /// Envoie un code SMS au numéro [rawPhone].
  /// Si [link] est vrai, le numéro sera associé au compte actuellement
  /// connecté (ancien compte e-mail) au lieu d'ouvrir une nouvelle session.
  ///
  /// Retourne [PhoneAuthStep.codeSent] quand le code est parti,
  /// [PhoneAuthStep.done] si Android a validé automatiquement le SMS,
  /// ou lève une [PhoneAuthError] avec un message en français.
  Future<PhoneAuthStep> sendCode(String rawPhone,
      {bool link = false, bool resend = false}) async {
    final phone = normalizePhone(rawPhone);
    if (!RegExp(r'^\+\d{9,15}$').hasMatch(phone)) {
      throw const PhoneAuthError('Numéro de téléphone invalide.');
    }
    try {
      if (kIsWeb) {
        _webConfirmation = link
            ? await _auth.currentUser!.linkWithPhoneNumber(phone)
            : await _auth.signInWithPhoneNumber(phone);
        return PhoneAuthStep.codeSent;
      }

      final completer = Completer<PhoneAuthStep>();
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,
        timeout: const Duration(seconds: 60),
        forceResendingToken: resend ? _resendToken : null,
        verificationCompleted: (cred) async {
          // Android : SMS lu automatiquement
          try {
            await _applyCredential(cred, link: link);
            if (!completer.isCompleted) {
              completer.complete(PhoneAuthStep.done);
            }
            autoVerified.value = true;
          } on FirebaseAuthException catch (e) {
            if (!completer.isCompleted) {
              completer.completeError(PhoneAuthError(_frMessage(e.code)));
            }
          }
        },
        verificationFailed: (e) {
          if (!completer.isCompleted) {
            completer.completeError(PhoneAuthError(_frMessage(e.code)));
          }
        },
        codeSent: (verificationId, resendToken) {
          _verificationId = verificationId;
          _resendToken = resendToken;
          if (!completer.isCompleted) {
            completer.complete(PhoneAuthStep.codeSent);
          }
        },
        codeAutoRetrievalTimeout: (verificationId) {
          _verificationId = verificationId;
        },
      );
      return completer.future;
    } on FirebaseAuthException catch (e) {
      throw PhoneAuthError(_frMessage(e.code));
    } on PhoneAuthError {
      rethrow;
    } catch (e) {
      if (kDebugMode) debugPrint('sendCode error: $e');
      throw const PhoneAuthError(
          "Impossible d'envoyer le SMS. Vérifiez votre connexion.");
    }
  }

  /// Devient vrai quand Android a validé le SMS automatiquement
  /// (l'écran de saisie du code peut alors se fermer seul).
  final ValueNotifier<bool> autoVerified = ValueNotifier(false);

  /// Vérifie le code SMS saisi. Retourne null si succès.
  Future<String?> verifyCode(String code, {bool link = false}) async {
    final smsCode = code.trim();
    if (smsCode.length < 6) return 'Entrez le code à 6 chiffres reçu par SMS.';
    try {
      if (kIsWeb) {
        if (_webConfirmation == null) return 'Demandez un nouveau code.';
        if (link) {
          await _webConfirmation!.confirm(smsCode);
        } else {
          _lastCred = await _webConfirmation!.confirm(smsCode);
        }
      } else {
        if (_verificationId == null) return 'Demandez un nouveau code.';
        final cred = PhoneAuthProvider.credential(
            verificationId: _verificationId!, smsCode: smsCode);
        await _applyCredential(cred, link: link);
      }
      if (link) await _savePhoneOnProfile();
      return null;
    } on FirebaseAuthException catch (e) {
      return _frMessage(e.code);
    } catch (_) {
      return 'Vérification impossible. Réessayez.';
    }
  }

  Future<void> _applyCredential(PhoneAuthCredential cred,
      {required bool link}) async {
    if (link) {
      await _auth.currentUser!.linkWithCredential(cred);
      await _savePhoneOnProfile();
    } else {
      _lastCred = await _auth.signInWithCredential(cred);
    }
  }

  /// Résultat de la dernière connexion par code SMS.
  UserCredential? _lastCred;

  /// Vrai si le dernier code SMS a créé un nouveau compte Firebase.
  bool get _lastWasNewUser => _lastCred?.additionalUserInfo?.isNewUser ?? false;

  bool get _hasPassword =>
      _auth.currentUser?.providerData.any((p) => p.providerId == 'password') ??
      false;

  /// Identifiant technique associé au mot de passe : le numéro sert
  /// d'identifiant, aucun e-mail n'est envoyé à cette adresse.
  static String phoneLoginId(String rawPhone) {
    final digits = normalizePhone(rawPhone).replaceAll(RegExp(r'\D'), '');
    return '$digits@tel.tictac.app';
  }

  /// Connexion avec numéro de téléphone + mot de passe (sans SMS).
  Future<String?> signInWithPhonePassword(
      String rawPhone, String password) async {
    if (password.isEmpty) return 'Entrez votre mot de passe.';
    try {
      await _auth.signInWithEmailAndPassword(
          email: phoneLoginId(rawPhone), password: password);
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
        case 'invalid-email':
          return 'Numéro ou mot de passe incorrect.';
        default:
          return _frMessage(e.code);
      }
    } catch (_) {
      return 'Erreur de connexion. Vérifiez votre réseau.';
    }
  }

  /// Fin de l'inscription, après vérification du numéro par SMS :
  /// associe le mot de passe au compte et crée le profil.
  Future<String?> finishSignup(String name, String password) async {
    final user = _auth.currentUser;
    if (user == null) return 'Session expirée. Recommencez.';
    if (!_lastWasNewUser && _hasPassword) {
      await signOut();
      return 'Un compte existe déjà avec ce numéro. Connectez-vous.';
    }
    try {
      if (!_hasPassword) {
        await user.linkWithCredential(EmailAuthProvider.credential(
            email: phoneLoginId(user.phoneNumber ?? ''), password: password));
      }
      return await completeProfile(name);
    } on FirebaseAuthException catch (e) {
      return _frMessage(e.code);
    } catch (_) {
      return "Erreur lors de la création du compte. Réessayez.";
    }
  }

  /// Fin de « Mot de passe oublié », après vérification par SMS :
  /// enregistre le nouveau mot de passe.
  Future<String?> finishPasswordReset(String newPassword) async {
    final user = _auth.currentUser;
    if (user == null) return 'Session expirée. Recommencez.';
    if (_lastWasNewUser) {
      // Le code SMS a créé un compte vide : aucun compte n'existait.
      try {
        await user.delete();
      } catch (_) {}
      await signOut();
      return 'Aucun compte associé à ce numéro. Créez un compte.';
    }
    try {
      if (_hasPassword) {
        await user.updatePassword(newPassword);
      } else {
        await user.linkWithCredential(EmailAuthProvider.credential(
            email: phoneLoginId(user.phoneNumber ?? ''),
            password: newPassword));
      }
      return null;
    } on FirebaseAuthException catch (e) {
      return _frMessage(e.code);
    } catch (_) {
      return 'Impossible de changer le mot de passe. Réessayez.';
    }
  }

  Future<void> _savePhoneOnProfile() async {
    final user = _auth.currentUser;
    final phone = user?.phoneNumber;
    if (user == null || phone == null || phone.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({'phone': phone, 'login_phone': phone}, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Vrai si le compte connecté doit encore compléter son profil
  /// (première connexion par téléphone : nom à renseigner).
  Future<bool> needsProfile() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final name = (doc.data()?['name'] as String?)?.trim() ?? '';
      return !doc.exists || name.isEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Crée le profil Firestore d'un nouveau compte téléphone.
  /// Le numéro de connexion sert aussi de contact WhatsApp des annonces.
  Future<String?> completeProfile(String name) async {
    final user = _auth.currentUser;
    if (user == null) return 'Vous devez être connecté.';
    if (name.trim().length < 2) return 'Entrez votre nom complet.';
    try {
      await user.updateDisplayName(name.trim());
      final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);
      final existing = await ref.get();
      await ref.set({
        'name': name.trim(),
        'phone': user.phoneNumber ?? '',
        'login_phone': user.phoneNumber ?? '',
        if (!existing.exists) ...{
          'role': 'user',
          'is_verified': false,
          'created_at': FieldValue.serverTimestamp(),
        },
      }, SetOptions(merge: true));
      return null;
    } catch (_) {
      return "Erreur lors de la création du profil. Réessayez.";
    }
  }

  /// Vrai si un numéro de téléphone est associé au compte connecté.
  bool get hasPhoneLogin => (_auth.currentUser?.phoneNumber ?? '').isNotEmpty;

  /// Connexion e-mail / mot de passe — conservée uniquement pour les
  /// anciens comptes, le temps qu'ils associent leur numéro.
  Future<String?> signInWithEmail(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return null;
    } on FirebaseAuthException catch (e) {
      return _frMessage(e.code);
    } catch (_) {
      return 'Erreur de connexion. Vérifiez votre réseau.';
    }
  }

  /// Met à jour le profil (nom, téléphone et/ou photo en base64 data URI).
  Future<String?> updateProfile(
      {String? name, String? phone, String? photo}) async {
    final user = _auth.currentUser;
    if (user == null) return 'Vous devez être connecté.';
    try {
      final data = <String, dynamic>{};
      if (name != null && name.trim().isNotEmpty) {
        data['name'] = name.trim();
        await user.updateDisplayName(name.trim());
      }
      if (phone != null && phone.trim().isNotEmpty) {
        data['phone'] = normalizePhone(phone);
      }
      if (photo != null) {
        data['photo'] = photo;
      }
      if (data.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set(data, SetOptions(merge: true));
      }
      return null;
    } catch (_) {
      return 'Erreur lors de la mise à jour. Réessayez.';
    }
  }

  /// Normalise un numéro RDC au format international +243XXXXXXXXX.
  static String normalizePhone(String raw) {
    var p = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (p.startsWith('+')) return p;
    if (p.startsWith('243')) return '+$p';
    if (p.startsWith('0')) return '+243${p.substring(1)}';
    return '+243$p';
  }

  Future<void> signOut() {
    _verificationId = null;
    _webConfirmation = null;
    _lastCred = null;
    autoVerified.value = false;
    clearAdminCache();
    NotificationsService.instance.stopWatching();
    return _auth.signOut();
  }

  bool? _isAdminCache;

  /// Valeur admin connue en cache (false si pas encore vérifiée).
  bool get isAdminSync => _isAdminCache ?? false;

  /// Vérifie si l'utilisateur connecté est administrateur
  /// (champ role == 'admin' dans son profil Firestore).
  Future<bool> isAdmin() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    if (_isAdminCache != null) return _isAdminCache!;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      _isAdminCache = (doc.data()?['role'] as String?) == 'admin';
      if (_isAdminCache == true) {
        // Démarrer l'écoute des paiements à valider (cloche admin)
        NotificationsService.instance.startWatching();
      }
      return _isAdminCache!;
    } catch (_) {
      return false;
    }
  }

  /// Réinitialise le cache admin (à appeler à la déconnexion).
  void clearAdminCache() => _isAdminCache = null;

  /// Récupère le profil Firestore de l'utilisateur connecté.
  Future<Map<String, dynamic>?> fetchProfile() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      return doc.data();
    } catch (_) {
      return null;
    }
  }

  String _frMessage(String code) {
    switch (code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Email ou mot de passe incorrect.';
      case 'invalid-email':
        return 'Adresse email invalide.';
      case 'user-disabled':
        return 'Ce compte a été désactivé.';
      case 'too-many-requests':
        return 'Trop de tentatives. Réessayez plus tard.';
      case 'email-already-in-use':
        return 'Un compte existe déjà avec ce numéro (ou cet e-mail).';
      case 'weak-password':
        return 'Mot de passe trop faible (6 caractères min).';
      case 'operation-not-allowed':
        return "Ce mode de connexion n'est pas activé dans Firebase "
            "(Authentication > Sign-in method).";
      case 'billing-not-enabled':
        return "L'envoi de SMS nécessite le forfait Blaze de Firebase.";
      case 'requires-recent-login':
        return 'Session expirée. Recommencez la vérification par SMS.';
      case 'network-request-failed':
        return 'Problème de connexion internet.';
      case 'invalid-phone-number':
        return 'Numéro de téléphone invalide.';
      case 'invalid-verification-code':
        return 'Code incorrect. Vérifiez le SMS reçu.';
      case 'session-expired':
      case 'code-expired':
        return 'Code expiré. Demandez un nouveau code.';
      case 'quota-exceeded':
        return 'Trop de SMS envoyés. Réessayez plus tard.';
      case 'credential-already-in-use':
      case 'provider-already-linked':
        return 'Ce numéro est déjà associé à un autre compte.';
      case 'missing-client-identifier':
      case 'app-not-authorized':
        return "Application non autorisée pour l'envoi de SMS.";
      default:
        return 'Erreur ($code). Réessayez.';
    }
  }
}

/// Étape du flux de connexion par téléphone.
enum PhoneAuthStep { codeSent, done }

/// Erreur lisible (en français) du flux de connexion par téléphone.
class PhoneAuthError implements Exception {
  final String message;
  const PhoneAuthError(this.message);
  @override
  String toString() => message;
}
