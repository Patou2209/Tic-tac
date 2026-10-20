import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Statuts de certification d'un utilisateur.
class CertStatus {
  /// Aucune demande
  static const String none = 'none';

  /// Demande faite, en attente de paiement
  static const String pending = 'pending';

  /// Paiement declare, en attente de validation admin
  static const String reviewing = 'reviewing';

  /// Utilisateur certifie
  static const String certified = 'certified';

  static String label(String s) {
    switch (s) {
      case pending:
        return 'En attente de paiement';
      case reviewing:
        return 'Paiement en validation';
      case certified:
        return 'Certifié';
      default:
        return 'Non certifié';
    }
  }
}

/// Service de certification des utilisateurs.
/// Flux : le user demande la certification -> paie par Mobile Money ->
/// declare son paiement -> l'admin valide -> badge Certifié.
class CertificationService {
  CertificationService._();
  static final CertificationService instance = CertificationService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Statut de certification de l'utilisateur connecte.
  Future<String> myStatus() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return CertStatus.none;
    try {
      final doc = await _db.collection('users').doc(user.uid).get();
      return (doc.data()?['certification_status'] as String?) ??
          CertStatus.none;
    } catch (_) {
      return CertStatus.none;
    }
  }

  /// L'utilisateur demande la certification (etape 1).
  Future<String?> requestCertification() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'Vous devez être connecté.';
    try {
      await _db.collection('users').doc(user.uid).set({
        'certification_status': CertStatus.pending,
        'certification_requested_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('requestCertification error: $e');
      return 'Erreur lors de la demande. Réessayez.';
    }
  }

  /// L'utilisateur declare son paiement (etape 2).
  Future<String?> declarePayment({
    required String method,
    required String payerNumber,
    String reference = '',
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'Vous devez être connecté.';
    try {
      await _db.collection('users').doc(user.uid).set({
        'certification_status': CertStatus.reviewing,
        'certification_payment_method': method,
        'certification_payer_number': payerNumber,
        'certification_payment_reference': reference,
        'certification_declared_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('cert declarePayment error: $e');
      return 'Erreur lors de la déclaration. Réessayez.';
    }
  }

  /// Demandes de certification en attente de validation (admin).
  Future<List<Map<String, dynamic>>> pendingRequests() async {
    try {
      final snap = await _db
          .collection('users')
          .where('certification_status', isEqualTo: CertStatus.reviewing)
          .get();
      final list = snap.docs.map((d) {
        final data = d.data();
        data['uid'] = d.id;
        return data;
      }).toList();
      // Tri en memoire (pas d'index composite requis)
      list.sort((a, b) {
        final ta = a['certification_declared_at'];
        final tb = b['certification_declared_at'];
        final da = ta is Timestamp ? ta.toDate() : DateTime(2000);
        final db2 = tb is Timestamp ? tb.toDate() : DateTime(2000);
        return db2.compareTo(da);
      });
      return list;
    } catch (e) {
      if (kDebugMode) debugPrint('cert pendingRequests error: $e');
      return [];
    }
  }

  /// L'admin valide la certification d'un utilisateur.
  Future<String?> approve(String uid) async {
    try {
      await _db.collection('users').doc(uid).set({
        'certification_status': CertStatus.certified,
        'is_certified': true,
        'certified_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('cert approve error: $e');
      return 'Impossible de valider la certification.';
    }
  }

  /// L'admin refuse le paiement (retour en attente de paiement).
  Future<String?> reject(String uid) async {
    try {
      await _db.collection('users').doc(uid).set({
        'certification_status': CertStatus.pending,
      }, SetOptions(merge: true));
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('cert reject error: $e');
      return 'Impossible de rejeter la demande.';
    }
  }

  /// L'admin retire la certification d'un utilisateur.
  Future<String?> revoke(String uid) async {
    try {
      await _db.collection('users').doc(uid).set({
        'certification_status': CertStatus.none,
        'is_certified': false,
      }, SetOptions(merge: true));
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('cert revoke error: $e');
      return 'Impossible de retirer la certification.';
    }
  }

  /// Verifie si un utilisateur (par uid) est certifie.
  Future<bool> isCertified(String uid) async {
    if (uid.isEmpty) return false;
    try {
      final doc = await _db.collection('users').doc(uid).get();
      return (doc.data()?['is_certified'] as bool?) ?? false;
    } catch (_) {
      return false;
    }
  }
}
