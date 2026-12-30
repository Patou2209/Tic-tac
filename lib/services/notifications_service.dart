import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Une notification destinée à un utilisateur.
class AppNotification {
  final String id;
  final String title;
  final String body;
  final String type; // payment_approved | payment_rejected | info
  final String adId;
  final bool read;
  final DateTime createdAt;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.adId = '',
    this.read = false,
    required this.createdAt,
  });

  factory AppNotification.fromMap(String id, Map<String, dynamic> m) {
    final ts = m['created_at'];
    return AppNotification(
      id: id,
      title: (m['title'] as String?) ?? '',
      body: (m['body'] as String?) ?? '',
      type: (m['type'] as String?) ?? 'info',
      adId: (m['ad_id'] as String?) ?? '',
      read: (m['read'] as bool?) ?? false,
      createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }

  /// Ancienneté lisible (« il y a 2 h »).
  String get timeAgo {
    final d = DateTime.now().difference(createdAt);
    if (d.inMinutes < 1) return "à l'instant";
    if (d.inMinutes < 60) return 'il y a ${d.inMinutes} min';
    if (d.inHours < 24) return 'il y a ${d.inHours} h';
    if (d.inDays == 1) return 'hier';
    if (d.inDays < 7) return 'il y a ${d.inDays} jours';
    return '${createdAt.day.toString().padLeft(2, '0')}/'
        '${createdAt.month.toString().padLeft(2, '0')}/${createdAt.year}';
  }
}

/// Notifications internes à l'application.
///
/// Elles informent l'annonceur des décisions prises sur ses annonces :
/// paiement validé, paiement refusé. Stockées dans Firestore sous
/// `notifications`, elles restent consultables à tout moment.
class NotificationsService {
  NotificationsService._();
  static final NotificationsService instance = NotificationsService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Flux du nombre de notifications non lues de l'utilisateur connecté.
  Stream<int> unreadCount() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(0);
    // Requête simple (deux égalités) : aucun index composite requis.
    return _db
        .collection('notifications')
        .where('user_id', isEqualTo: uid)
        .where('read', isEqualTo: false)
        .snapshots()
        .map((s) => s.docs.length)
        .handleError((_) => 0);
  }

  /// Notifications de l'utilisateur connecté, les plus récentes d'abord.
  Future<List<AppNotification>> fetch() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return [];
    try {
      final snap = await _db
          .collection('notifications')
          .where('user_id', isEqualTo: uid)
          .get();
      final list = snap.docs
          .map((d) => AppNotification.fromMap(d.id, d.data()))
          .toList();
      // Tri en mémoire : évite un index composite sur user_id+created_at.
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    } catch (e) {
      if (kDebugMode) debugPrint('NotificationsService.fetch: $e');
      return [];
    }
  }

  /// Supprime définitivement une notification.
  Future<String?> delete(String id) async {
    try {
      await _db.collection('notifications').doc(id).delete();
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('NotificationsService.delete: $e');
      return 'Suppression impossible.';
    }
  }

  /// Marque toutes les notifications de l'utilisateur comme lues.
  Future<void> markAllRead() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final snap = await _db
          .collection('notifications')
          .where('user_id', isEqualTo: uid)
          .where('read', isEqualTo: false)
          .get();
      final batch = _db.batch();
      for (final d in snap.docs) {
        batch.update(d.reference, {'read': true});
      }
      await batch.commit();
    } catch (e) {
      if (kDebugMode) debugPrint('NotificationsService.markAllRead: $e');
    }
  }

  /// (Admin) Informe un annonceur que le paiement de son annonce a été
  /// validé et que celle-ci est désormais visible du public.
  Future<void> notifyPaymentApproved({
    required String userId,
    required String adId,
    required String adTitle,
  }) =>
      _create(
        userId: userId,
        adId: adId,
        type: 'payment_approved',
        title: 'Paiement confirmé',
        body: 'Bonne nouvelle ! Le paiement de votre annonce '
            '« $adTitle » a été confirmé par notre équipe. '
            'Elle est désormais visible par tous les utilisateurs '
            'de Tic-Tac. Merci de votre confiance.',
      );

  /// (Admin) Informe un annonceur que le paiement déclaré n'a pas pu
  /// être vérifié, en l'invitant à soumettre une nouvelle référence.
  Future<void> notifyPaymentRejected({
    required String userId,
    required String adId,
    required String adTitle,
    String reason = '',
  }) =>
      _create(
        userId: userId,
        adId: adId,
        type: 'payment_rejected',
        title: 'Paiement non confirmé',
        body: 'Nous n\'avons pas pu vérifier le paiement de votre annonce '
            '« $adTitle ».'
            '${reason.isNotEmpty ? ' Motif : $reason.' : ''} '
            'Votre annonce reste enregistrée : vérifiez la référence de '
            'votre transaction puis soumettez-la à nouveau depuis '
            '« Mes annonces ». Notre équipe reste à votre disposition.',
      );

  /// (Admin) Informe l'utilisateur que sa recharge a été créditée.
  Future<void> notifyTopUpApproved({
    required String userId,
    required String montant,
    required String solde,
  }) =>
      _create(
        userId: userId,
        adId: '',
        type: 'topup_approved',
        title: 'Recharge créditée',
        body: 'Votre recharge de $montant a bien été créditée sur votre '
            'compte Tic-Tac. Votre solde est désormais de $solde. '
            'Vous pouvez publier vos annonces sans attendre. '
            'Merci de votre confiance.',
      );

  /// (Admin) Informe l'utilisateur que sa recharge n'a pas été validée.
  Future<void> notifyTopUpRejected({
    required String userId,
    required String montant,
    String reason = '',
  }) =>
      _create(
        userId: userId,
        adId: '',
        type: 'topup_rejected',
        title: 'Recharge non confirmée',
        body: 'Nous n\'avons pas pu vérifier votre recharge de $montant.'
            '${reason.isNotEmpty ? ' Motif : $reason.' : ''} '
            'Aucun montant n\'a été débité de votre compte Tic-Tac. '
            'Vérifiez la référence de votre transaction puis déclarez-la '
            'à nouveau depuis « Recharger mon compte ». '
            'Notre équipe reste à votre disposition.',
      );

  Future<void> _create({
    required String userId,
    required String adId,
    required String type,
    required String title,
    required String body,
  }) async {
    if (userId.isEmpty) return;
    try {
      await _db.collection('notifications').add({
        'user_id': userId,
        'ad_id': adId,
        'type': type,
        'title': title,
        'body': body,
        'read': false,
        'created_at': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (kDebugMode) debugPrint('NotificationsService._create: $e');
    }
  }
}
