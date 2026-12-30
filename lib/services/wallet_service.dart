import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Pack de recharge proposé à l'utilisateur.
class TopUpPack {
  final double amountUsd;

  /// Bonus éventuel offert sur les gros montants (en dollars).
  final double bonusUsd;

  const TopUpPack(this.amountUsd, {this.bonusUsd = 0});

  double get totalUsd => amountUsd + bonusUsd;

  String get label => amountUsd % 1 == 0
      ? '${amountUsd.toInt()} \$'
      : '${amountUsd.toStringAsFixed(2)} \$';

  String get bonusLabel =>
      bonusUsd <= 0 ? '' : '+ ${bonusUsd.toStringAsFixed(bonusUsd % 1 == 0 ? 0 : 2)} \$ offert';
}

/// Packs disponibles. Plus le montant est élevé, plus le bonus est
/// avantageux : cela encourage les recharges groupées et limite le
/// nombre d'opérations Mobile Money à valider.
const List<TopUpPack> kTopUpPacks = [
  TopUpPack(2),
  TopUpPack(5),
  TopUpPack(10, bonusUsd: 1),
  TopUpPack(20, bonusUsd: 3),
  TopUpPack(50, bonusUsd: 10),
  TopUpPack(100, bonusUsd: 25),
];

/// Statuts d'une demande de recharge.
class TopUpStatus {
  static const pending = 'pending'; // créée, règlement non déclaré
  static const reviewing = 'reviewing'; // référence déclarée, à valider
  static const approved = 'approved'; // créditée
  static const rejected = 'rejected';
}

/// Une demande de recharge du portefeuille.
class TopUpRequest {
  final String id;
  final String userId;
  final double amountUsd;
  final double creditedUsd;
  final String status;
  final String method;
  final String payerNumber;
  final String reference;
  final DateTime createdAt;

  const TopUpRequest({
    required this.id,
    required this.userId,
    required this.amountUsd,
    required this.creditedUsd,
    required this.status,
    required this.method,
    required this.payerNumber,
    required this.reference,
    required this.createdAt,
  });

  bool get isPending => status == TopUpStatus.pending;
  bool get isReviewing => status == TopUpStatus.reviewing;

  static TopUpRequest? fromDoc(String id, Map<String, dynamic> m) {
    try {
      final ts = m['created_at'];
      return TopUpRequest(
        id: id,
        userId: (m['user_id'] as String?) ?? '',
        amountUsd: (m['amount_usd'] as num?)?.toDouble() ?? 0,
        creditedUsd: (m['credited_usd'] as num?)?.toDouble() ?? 0,
        status: (m['status'] as String?) ?? TopUpStatus.pending,
        method: (m['method'] as String?) ?? '',
        payerNumber: (m['payer_number'] as String?) ?? '',
        reference: (m['reference'] as String?) ?? '',
        createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Portefeuille Tic-Tac : l'utilisateur recharge une fois, puis publie
/// sans refaire une opération Mobile Money à chaque annonce.
class WalletService {
  WalletService._();
  static final WalletService instance = WalletService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  DocumentReference<Map<String, dynamic>>? _userRef() {
    final uid = _uid;
    if (uid == null) return null;
    return _db.collection('users').doc(uid);
  }

  /// Solde disponible, en dollars.
  Future<double> balance() async {
    final ref = _userRef();
    if (ref == null) return 0;
    try {
      final doc = await ref.get();
      final v = doc.data()?['wallet_usd'];
      return (v as num?)?.toDouble() ?? 0;
    } catch (e) {
      if (kDebugMode) debugPrint('WalletService.balance: $e');
      return 0;
    }
  }

  /// Suivi du solde en direct (affichage du tableau de bord).
  Stream<double> balanceStream() {
    final ref = _userRef();
    if (ref == null) return Stream<double>.value(0);
    return ref.snapshots().map(
          (d) => (d.data()?['wallet_usd'] as num?)?.toDouble() ?? 0,
        );
  }

  /// Débite le solde du prix d'une annonce.
  /// Renvoie `true` si le débit a pu être effectué.
  Future<bool> debit(double amountUsd, {String reason = 'annonce'}) async {
    final ref = _userRef();
    if (ref == null || amountUsd <= 0) return false;
    try {
      return await _db.runTransaction<bool>((tx) async {
        final snap = await tx.get(ref);
        final solde = (snap.data()?['wallet_usd'] as num?)?.toDouble() ?? 0;
        if (solde + 1e-9 < amountUsd) return false;
        tx.set(
          ref,
          {
            'wallet_usd': solde - amountUsd,
            'wallet_updated_at': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        return true;
      });
    } catch (e) {
      if (kDebugMode) debugPrint('WalletService.debit: $e');
      return false;
    }
  }

  /// Rembourse un montant (annonce refusée, annulation).
  Future<void> credit(double amountUsd, {String reason = ''}) async {
    final ref = _userRef();
    if (ref == null || amountUsd <= 0) return;
    try {
      await ref.set({
        'wallet_usd': FieldValue.increment(amountUsd),
        'wallet_updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      if (kDebugMode) debugPrint('WalletService.credit: $e');
    }
  }

  /// Crée une demande de recharge et renvoie son identifiant.
  Future<String?> createTopUp(TopUpPack pack) async {
    final uid = _uid;
    if (uid == null) return null;
    try {
      final doc = await _db.collection('topups').add({
        'user_id': uid,
        'amount_usd': pack.amountUsd,
        'credited_usd': pack.totalUsd,
        'status': TopUpStatus.pending,
        'method': '',
        'payer_number': '',
        'reference': '',
        'created_at': FieldValue.serverTimestamp(),
      });
      return doc.id;
    } catch (e) {
      if (kDebugMode) debugPrint('WalletService.createTopUp: $e');
      return null;
    }
  }

  /// L'utilisateur déclare son paiement : la demande passe « à valider ».
  Future<String?> declarePayment({
    required String topUpId,
    required String method,
    required String payerNumber,
    required String reference,
  }) async {
    try {
      await _db.collection('topups').doc(topUpId).update({
        'method': method,
        'payer_number': payerNumber,
        'reference': reference,
        'status': TopUpStatus.reviewing,
        'declared_at': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'Impossible d\'enregistrer votre déclaration : $e';
    }
  }

  /// Demandes de recharge de l'utilisateur connecté.
  Future<List<TopUpRequest>> myTopUps() async {
    final uid = _uid;
    if (uid == null) return [];
    try {
      final snap = await _db
          .collection('topups')
          .where('user_id', isEqualTo: uid)
          .get();
      final list = snap.docs
          .map((d) => TopUpRequest.fromDoc(d.id, d.data()))
          .whereType<TopUpRequest>()
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    } catch (e) {
      if (kDebugMode) debugPrint('WalletService.myTopUps: $e');
      return [];
    }
  }

  // ─── Côté administration ──────────────────────────────────────

  /// Recharges à traiter (déclarées par les utilisateurs).
  Future<List<TopUpRequest>> pendingTopUps() async {
    try {
      final snap = await _db
          .collection('topups')
          .where('status', isEqualTo: TopUpStatus.reviewing)
          .get();
      final list = snap.docs
          .map((d) => TopUpRequest.fromDoc(d.id, d.data()))
          .whereType<TopUpRequest>()
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    } catch (e) {
      if (kDebugMode) debugPrint('WalletService.pendingTopUps: $e');
      return [];
    }
  }

  /// Valide une recharge : le solde de l'utilisateur est crédité.
  Future<String?> approveTopUp(String topUpId) async {
    try {
      final doc = await _db.collection('topups').doc(topUpId).get();
      final m = doc.data();
      if (m == null) return 'Demande introuvable.';
      final uid = (m['user_id'] as String?) ?? '';
      final montant = (m['credited_usd'] as num?)?.toDouble() ?? 0;
      if (uid.isEmpty || montant <= 0) return 'Demande incomplète.';

      await _db.collection('users').doc(uid).set({
        'wallet_usd': FieldValue.increment(montant),
        'wallet_updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await doc.reference.update({
        'status': TopUpStatus.approved,
        'approved_at': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'Validation impossible : $e';
    }
  }

  /// Refuse une recharge, avec un motif facultatif.
  Future<String?> rejectTopUp(String topUpId, {String reason = ''}) async {
    try {
      await _db.collection('topups').doc(topUpId).update({
        'status': TopUpStatus.rejected,
        'reject_reason': reason,
        'rejected_at': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'Refus impossible : $e';
    }
  }
}
