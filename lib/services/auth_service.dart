import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'notifications_service.dart';

/// Service d'authentification Firebase pour Tic-Tac.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  User? get currentUser => _auth.currentUser;
  bool get isLoggedIn => _auth.currentUser != null;
  Stream<User?> get authState => _auth.authStateChanges();

  /// Connexion email / mot de passe.
  /// Retourne null si succès, sinon un message d'erreur en français.
  Future<String?> signIn(String email, String password) async {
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

  /// Inscription email / mot de passe + création du profil Firestore.
  /// Le [phone] sera utilisé comme numéro de contact des annonces (WhatsApp).
  Future<String?> signUp(
      String name, String email, String phone, String password) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await cred.user?.updateDisplayName(name.trim());
      // Profil Firestore
      await FirebaseFirestore.instance
          .collection('users')
          .doc(cred.user!.uid)
          .set({
        'name': name.trim(),
        'email': email.trim(),
        'phone': normalizePhone(phone),
        'role': 'user',
        'is_verified': false,
        'created_at': FieldValue.serverTimestamp(),
      });
      return null;
    } on FirebaseAuthException catch (e) {
      return _frMessage(e.code);
    } catch (_) {
      return "Erreur lors de l'inscription. Réessayez.";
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
        return 'Un compte existe déjà avec cet email.';
      case 'weak-password':
        return 'Mot de passe trop faible (6 caractères min).';
      case 'network-request-failed':
        return 'Problème de connexion internet.';
      default:
        return 'Erreur ($code). Réessayez.';
    }
  }
}
