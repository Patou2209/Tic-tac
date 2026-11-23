import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../firebase_options.dart';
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

  /// Crée un nouvel administrateur (compte Auth + profil Firestore).
  /// Utilise une app Firebase secondaire pour ne pas déconnecter
  /// l'admin actuellement connecté.
  Future<String?> createAdmin({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    FirebaseApp? secondary;
    try {
      // Réutiliser l'app secondaire si elle existe déjà (évite l'erreur
      // "duplicate-app" lors d'une 2e création d'admin).
      try {
        secondary = Firebase.app('adminCreator');
      } catch (_) {
        secondary = await Firebase.initializeApp(
          name: 'adminCreator',
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      final auth = FirebaseAuth.instanceFor(app: secondary);
      final cred = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await cred.user?.updateDisplayName(name.trim());
      await _db.collection('users').doc(cred.user!.uid).set({
        'name': name.trim(),
        'email': email.trim(),
        'phone':
            phone.trim().isEmpty ? '' : AuthService.normalizePhone(phone),
        'role': 'admin',
        'initial_admin': false,
        'is_verified': true,
        'created_by': AuthService.instance.currentUser?.uid,
        'created_at': FieldValue.serverTimestamp(),
      });
      await auth.signOut();
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          return 'Un compte existe déjà avec cet email.';
        case 'invalid-email':
          return 'Adresse email invalide.';
        case 'weak-password':
          return 'Mot de passe trop faible (6 caractères min).';
        default:
          return 'Erreur (${e.code}). Réessayez.';
      }
    } catch (e) {
      if (kDebugMode) debugPrint('createAdmin error: $e');
      return 'Impossible de créer l\'administrateur ($e).';
    } finally {
      // Ne pas supprimer l'app secondaire : sa suppression échoue
      // parfois sur le web et bloque les créations suivantes.
      try {
        if (secondary != null) {
          await FirebaseAuth.instanceFor(app: secondary).signOut();
        }
      } catch (_) {}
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
