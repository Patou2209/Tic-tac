import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'auth_service.dart';

/// Service de gestion des administrateurs et statistiques utilisateurs.
class AdminService {
  AdminService._();
  static final AdminService instance = AdminService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Nombre total d'utilisateurs inscrits.
  Future<int> usersCount() async {
    try {
      final agg = await _db.collection('users').count().get();
      return agg.count ?? 0;
    } catch (_) {
      try {
        final snap = await _db.collection('users').get();
        return snap.size;
      } catch (e) {
        if (kDebugMode) debugPrint('usersCount error: $e');
        return 0;
      }
    }
  }

  /// Liste des administrateurs (role == 'admin').
  Future<List<Map<String, dynamic>>> fetchAdmins() async {
    try {
      final snap = await _db
          .collection('users')
          .where('role', isEqualTo: 'admin')
          .get();
      final list = snap.docs.map((d) {
        final data = d.data();
        data['uid'] = d.id;
        return data;
      }).toList();
      // Admin principal en premier, puis par nom
      list.sort((a, b) {
        final ai = a['initial_admin'] == true ? 0 : 1;
        final bi = b['initial_admin'] == true ? 0 : 1;
        if (ai != bi) return ai.compareTo(bi);
        return ((a['name'] as String?) ?? '')
            .toLowerCase()
            .compareTo(((b['name'] as String?) ?? '').toLowerCase());
      });
      return list;
    } catch (e) {
      if (kDebugMode) debugPrint('fetchAdmins error: $e');
      return [];
    }
  }

  /// Donne les droits d'administration au compte inscrit avec le
  /// numéro [phone]. La connexion se faisant par téléphone (code WhatsApp), la
  /// personne doit d'abord avoir créé son compte dans l'application.
  Future<String?> promoteByPhone(String phone) async {
    final normalized = AuthService.normalizePhone(phone);
    if (!RegExp(r'^\+\d{9,15}$').hasMatch(normalized)) {
      return 'Numéro de téléphone invalide.';
    }
    try {
      var snap = await _db
          .collection('users')
          .where('login_phone', isEqualTo: normalized)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) {
        snap = await _db
            .collection('users')
            .where('phone', isEqualTo: normalized)
            .limit(1)
            .get();
      }
      if (snap.docs.isEmpty) {
        return 'Aucun compte trouvé avec le numéro $normalized. '
            'La personne doit d\'abord se connecter une fois à '
            'l\'application avec ce numéro.';
      }
      final doc = snap.docs.first;
      if (doc.data()['role'] == 'admin') {
        return 'Ce compte est déjà administrateur.';
      }
      await doc.reference.update({
        'role': 'admin',
        'initial_admin': false,
        'is_verified': true,
        'promoted_by': AuthService.instance.currentUser?.uid,
        'promoted_at': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('promoteByPhone error: $e');
      return 'Impossible d\'ajouter cet administrateur. Réessayez.';
    }
  }

  /// Modifie le nom / téléphone d'un administrateur.
  Future<String?> updateAdmin(String uid,
      {String? name, String? phone}) async {
    try {
      final data = <String, dynamic>{};
      if (name != null && name.trim().isNotEmpty) data['name'] = name.trim();
      if (phone != null && phone.trim().isNotEmpty) {
        data['phone'] = AuthService.normalizePhone(phone);
      }
      if (data.isNotEmpty) {
        await _db.collection('users').doc(uid).update(data);
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('updateAdmin error: $e');
      return 'Impossible de modifier cet administrateur.';
    }
  }

  /// Supprime un administrateur (retire ses droits — son compte
  /// redevient un compte utilisateur normal).
  /// L'admin principal (initial_admin == true) ne peut pas être supprimé.
  Future<String?> deleteAdmin(String uid) async {
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (doc.data()?['initial_admin'] == true) {
        return 'L\'administrateur principal ne peut pas être supprimé.';
      }
      await _db.collection('users').doc(uid).update({'role': 'user'});
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('deleteAdmin error: $e');
      return 'Impossible de supprimer cet administrateur.';
    }
  }
}
