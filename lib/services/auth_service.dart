import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

/// Service d'authentification Firebase pour Tic-Tac.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  User? get currentUser => _auth.currentUser;
  bool get isLoggedIn => _auth.currentUser != null;
  Stream<User?> get authState => _auth.authStateChanges();

  // ─── Vérification du numéro par code WhatsApp (OTP) ────────────────
  //
  // Le code est généré et envoyé par les Cloud Functions
  // (functions/index.js) via l'API WhatsApp Cloud : le token WhatsApp
  // ne quitte jamais le serveur.

  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'europe-west1');

  /// Envoie un code à 6 chiffres sur le WhatsApp du numéro [rawPhone].
  /// [purpose] : inscription, réinitialisation ou association du numéro.
  /// Lève une [PhoneAuthError] avec un message en français.
  Future<void> sendCode(String rawPhone, OtpPurpose purpose) async {
    final phone = normalizePhone(rawPhone);
    if (!RegExp(r'^\+\d{9,15}$').hasMatch(phone)) {
      throw const PhoneAuthError('Numéro de téléphone invalide.');
    }
    try {
      await _functions
          .httpsCallable('sendWhatsAppOtp')
          .call({'phone': phone, 'purpose': purpose.name});
    } on FirebaseFunctionsException catch (e) {
      throw PhoneAuthError(_fnMessage(e));
    } catch (e) {
      if (kDebugMode) debugPrint('sendCode error: $e');
      throw const PhoneAuthError(
          "Impossible d'envoyer le code WhatsApp. Vérifiez votre connexion.");
    }
  }

  /// Vérifie le code WhatsApp et termine l'opération :
  /// - inscription : crée le compte puis connecte l'utilisateur ;
  /// - réinitialisation : change le mot de passe puis connecte ;
  /// - association : ajoute le numéro au compte connecté.
  /// Retourne null si succès, sinon un message d'erreur.
  Future<String?> verifyCode(String rawPhone, String code, OtpPurpose purpose,
      {String? name, String? password}) async {
    final otp = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      return 'Entrez le code à 6 chiffres reçu sur WhatsApp.';
    }
    final phone = normalizePhone(rawPhone);
    try {
      final res = await _functions.httpsCallable('verifyWhatsAppOtp').call({
        'phone': phone,
        'code': otp,
        'purpose': purpose.name,
        if (name != null) 'name': name.trim(),
        if (password != null) 'password': password,
      });
      if (purpose == OtpPurpose.reset) {
        _resetTicket = (res.data as Map?)?['ticket'] as String?;
        if (_resetTicket == null) return 'Vérification impossible. Réessayez.';
      }
    } on FirebaseFunctionsException catch (e) {
      return _fnMessage(e);
    } catch (_) {
      return 'Vérification impossible. Réessayez.';
    }

    switch (purpose) {
      case OtpPurpose.link:
        await _auth.currentUser?.reload();
        await _savePhoneOnProfile();
        return null;
      case OtpPurpose.reset:
        // Le nouveau mot de passe est demandé ensuite
        // (voir [completePasswordReset]).
        return null;
      case OtpPurpose.signup:
        final err = await _signInWithRetry(phone, password ?? '');
        if (err != null) return err;
        return completeProfile(name ?? '');
    }
  }

  /// Ticket délivré par le serveur après un code « mot de passe oublié » valide.
  String? _resetTicket;

  /// Dernière étape de « Mot de passe oublié » (numéro déjà vérifié) :
  /// enregistre le nouveau mot de passe puis connecte l'utilisateur.
  Future<String?> completePasswordReset(
      String rawPhone, String newPassword) async {
    final ticket = _resetTicket;
    if (ticket == null) {
      return 'Vérification expirée. Recommencez « Mot de passe oublié ».';
    }
    final phone = normalizePhone(rawPhone);
    try {
      await _functions
          .httpsCallable('resetPasswordWithTicket')
          .call({'phone': phone, 'ticket': ticket, 'password': newPassword});
      _resetTicket = null;
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'deadline-exceeded') _resetTicket = null;
      return _fnMessage(e);
    } catch (_) {
      return 'Impossible de changer le mot de passe. Réessayez.';
    }
    final err = await _signInWithRetry(phone, newPassword);
    return err == null
        ? null
        : 'Mot de passe modifié. Connectez-vous avec le nouveau mot de passe.';
  }

  /// Juste après une modification du compte, Firebase peut refuser le
  /// premier jeton (validSince arrondi à la seconde) : on réessaie.
  Future<String?> _signInWithRetry(String phone, String password) async {
    String? err;
    for (var i = 0; i < 3; i++) {
      if (i > 0) await Future.delayed(Duration(milliseconds: 1500 * i));
      err = await signInWithPhonePassword(phone, password);
      if (err == null) return null;
    }
    return err;
  }

  String _fnMessage(FirebaseFunctionsException e) {
    // Les fonctions renvoient déjà des messages en français.
    final m = e.message;
    if (m != null && m.isNotEmpty && e.code != 'internal') return m;
    if (e.code == 'unavailable') return 'Problème de connexion internet.';
    return 'Erreur du serveur. Réessayez.';
  }

  /// Identifiant technique associé au mot de passe : le numéro sert
  /// d'identifiant, aucun e-mail n'est envoyé à cette adresse.
  static String phoneLoginId(String rawPhone) {
    final digits = normalizePhone(rawPhone).replaceAll(RegExp(r'\D'), '');
    return '$digits@tel.tictac.app';
  }

  /// Connexion avec numéro de téléphone + mot de passe.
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
          final detail = e.message ?? '';
          if (kDebugMode) debugPrint('signIn ${e.code}: $detail');
          // Firebase masque certaines causes sous le code 'unknown' :
          // on inspecte le message brut pour afficher la vraie raison.
          if (detail.contains('PERMISSION_DENIED') ||
              detail.contains('ACCESS_DENIED') ||
              detail.contains('API key not valid') ||
              detail.contains('requests-to-this-api')) {
            return "Cette version de l'application n'est pas autorisée à se "
                "connecter (clé API restreinte). Contactez le support.";
          }
          if (detail.contains('INVALID_LOGIN_CREDENTIALS') ||
              detail.contains('INVALID_PASSWORD')) {
            return 'Numéro ou mot de passe incorrect.';
          }
          if (detail.contains('network') || detail.contains('NETWORK')) {
            return 'Problème de connexion internet.';
          }
          return _frMessage(e.code);
      }
    } catch (_) {
      return 'Erreur de connexion. Vérifiez votre réseau.';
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
    clearAdminCache();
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
      case 'requires-recent-login':
        return 'Session expirée. Reconnectez-vous.';
      case 'network-request-failed':
        return 'Problème de connexion internet.';
      case 'invalid-phone-number':
        return 'Numéro de téléphone invalide.';
      case 'credential-already-in-use':
      case 'provider-already-linked':
        return 'Ce numéro est déjà associé à un autre compte.';
      case 'user-token-expired':
        return 'Session expirée. Reconnectez-vous.';
      case 'app-not-authorized':
      case 'api-key-not-valid':
      case 'permission-denied':
        return "Cette version de l'application n'est pas autorisée à se "
            "connecter (clé API restreinte). Contactez le support.";
      case 'unknown':
        return 'Connexion impossible. Vérifiez votre réseau puis réessayez.';
      default:
        return 'Erreur ($code). Réessayez.';
    }
  }
}

/// Opération pour laquelle un code WhatsApp est demandé.
enum OtpPurpose { signup, reset, link }

/// Erreur lisible (en français) du flux de connexion par téléphone.
class PhoneAuthError implements Exception {
  final String message;
  const PhoneAuthError(this.message);
  @override
  String toString() => message;
}
