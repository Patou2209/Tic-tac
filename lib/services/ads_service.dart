import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/ad_model.dart';
import 'notifications_service.dart';
import 'settings_service.dart';
import 'storage_service.dart';

/// Service de chargement des annonces depuis Firestore.
/// Requêtes simples (sans orderBy composé) + tri en mémoire
/// pour éviter les index composites.
class AdsService {
  AdsService._();
  static final AdsService instance = AdsService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  List<AdModel>? _cache;

  /// ID de la dernière annonce publiée (utilisé pour le flux de paiement).
  String? lastPublishedAdId;

  /// Charge toutes les annonces (avec cache mémoire).
  Future<List<AdModel>> fetchAll({bool forceRefresh = false}) async {
    if (_cache != null && !forceRefresh) return _cache!;
    try {
      final snap = await _db.collection('ads').get();
      final ads = snap.docs
          .map((d) => _fromFirestore(d.id, d.data()))
          .whereType<AdModel>()
          .toList();
      // Tri en mémoire : plus récentes d'abord
      ads.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _cache = ads;
      return ads;
    } catch (e) {
      if (kDebugMode) debugPrint('AdsService.fetchAll error: $e');
      rethrow;
    }
  }

  /// Annonces publiques : actives, non expirées et payées (ou gratuites)
  Future<List<AdModel>> fetchActive({bool forceRefresh = false}) async {
    final all = await fetchAll(forceRefresh: forceRefresh);
    return all.where((a) => a.isOnline).toList();
  }

  /// Vérifie qu'aucune des photos n'est déjà utilisée par une autre
  /// annonce. [hashes] : empreintes SHA-256 des photos, [dataUris] :
  /// photos encodées (pour les anciennes annonces sans empreintes).
  /// Retourne true si au moins une photo a déjà été utilisée.
  Future<bool> isPhotoReused(List<String> hashes, List<String> dataUris,
      {String? excludeAdId}) async {
    if (hashes.isEmpty) return false;
    final snap = await _db
        .collection('ads')
        .where('photo_hashes', arrayContainsAny: hashes)
        .get();
    if (snap.docs.any((d) => d.id != excludeAdId)) return true;
    // Anciennes annonces (publiées avant les empreintes) : comparaison
    // directe des photos déjà chargées.
    final all = await fetchAll();
    final wanted = dataUris.toSet();
    return all.any(
        (a) => a.id != excludeAdId && a.photos.any((p) => wanted.contains(p)));
  }

  /// Renouvelle une annonce expirée pour la durée de validité
  /// configurée par l'admin (30 jours par défaut).
  /// [needsPayment] : si true, l'annonce repasse en attente de paiement.
  Future<String?> renewAd(String adId, {bool needsPayment = false}) async {
    try {
      final days = (await SettingsService.instance.fetch()).adValidityDays;
      await _db.collection('ads').doc(adId).update({
        'expires_at':
            Timestamp.fromDate(DateTime.now().add(Duration(days: days))),
        'status': AdStatus.active,
        if (needsPayment) 'payment_status': AdPayment.pending,
      });
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('renewAd error: $e');
      return 'Impossible de renouveler l\'annonce. Réessayez.';
    }
  }

  /// Déclare un paiement : l'utilisateur indique l'opérateur et le numéro
  /// utilisé. L'annonce passe en validation (reviewing).
  Future<String?> declarePayment({
    required String adId,
    required String method, // mpesa | orange | airtel
    required String payerNumber,
    String reference = '',
  }) async {
    try {
      await _db.collection('ads').doc(adId).update({
        'payment_status': AdPayment.reviewing,
        'payment_method': method,
        'payment_payer_number': payerNumber,
        'payment_reference': reference,
        'payment_declared_at': FieldValue.serverTimestamp(),
      });
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('declarePayment error: $e');
      return 'Impossible d\'envoyer la déclaration de paiement.';
    }
  }

  // ─── Méthodes ADMIN ───────────────────────────────────────

  /// (Admin) Valide le paiement d'une annonce → elle passe en ligne.
  Future<String?> approvePayment(String adId) async {
    try {
      final snap = await _db.collection('ads').doc(adId).get();
      final data = snap.data() ?? {};
      await _db.collection('ads').doc(adId).update({
        'payment_status': AdPayment.approved,
        'payment_approved_at': FieldValue.serverTimestamp(),
        // Reference de l'anciennete affichee cote utilisateur.
        'online_at': FieldValue.serverTimestamp(),
      });
      // Prévenir l'annonceur : son annonce est en ligne.
      await NotificationsService.instance.notifyPaymentApproved(
        userId: (data['user_id'] as String?) ?? '',
        adId: adId,
        adTitle: (data['title'] as String?) ?? 'votre annonce',
      );
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('approvePayment error: $e');
      return 'Impossible de valider le paiement.';
    }
  }

  /// (Admin) Rejette un paiement déclaré → retour en attente de paiement.
  Future<String?> rejectPayment(String adId, {String reason = ''}) async {
    try {
      final snap = await _db.collection('ads').doc(adId).get();
      final data = snap.data() ?? {};
      await _db.collection('ads').doc(adId).update({
        'payment_status': AdPayment.pending,
        'payment_rejected_at': FieldValue.serverTimestamp(),
        if (reason.isNotEmpty) 'payment_reject_reason': reason,
      });
      // Prévenir l'annonceur, avec le motif s'il a été précisé.
      await NotificationsService.instance.notifyPaymentRejected(
        userId: (data['user_id'] as String?) ?? '',
        adId: adId,
        adTitle: (data['title'] as String?) ?? 'votre annonce',
        reason: reason,
      );
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('rejectPayment error: $e');
      return 'Impossible de rejeter le paiement.';
    }
  }

  /// (Admin) Met une annonce en vedette (section « Annonces en vedette »
  /// de l'accueil) ou l'en retire.
  Future<String?> setFeatured(String adId, bool featured) async {
    try {
      await _db.collection('ads').doc(adId).update({'is_top_ad': featured});
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('setFeatured error: $e');
      return 'Impossible de modifier la mise en vedette.';
    }
  }

  /// (Admin) Retire une annonce de la plateforme (statut indisponible).
  Future<String?> adminRemoveAd(String adId) =>
      updateStatus(adId, AdStatus.unavailable);

  /// (Admin) Données brutes de paiement d'une annonce.
  Future<Map<String, dynamic>?> fetchPaymentInfo(String adId) async {
    try {
      final doc = await _db.collection('ads').doc(adId).get();
      return doc.data();
    } catch (_) {
      return null;
    }
  }

  /// Une annonce par son identifiant (lien partagé, notification).
  Future<AdModel?> fetchById(String adId) async {
    try {
      final doc = await _db.collection('ads').doc(adId).get();
      if (!doc.exists) return null;
      return _fromFirestore(doc.id, doc.data() ?? {});
    } catch (e) {
      if (kDebugMode) debugPrint('AdsService.fetchById error: $e');
      return null;
    }
  }

  /// Annonces d'un utilisateur (tous statuts confondus)
  Future<List<AdModel>> fetchByUser(String userId) async {
    try {
      final snap =
          await _db.collection('ads').where('user_id', isEqualTo: userId).get();
      final ads = snap.docs
          .map((d) => _fromFirestore(d.id, d.data()))
          .whereType<AdModel>()
          .toList();
      ads.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return ads;
    } catch (e) {
      if (kDebugMode) debugPrint('AdsService.fetchByUser error: $e');
      rethrow;
    }
  }

  /// Recherche par mot-clé (titre, description, catégorie) et ville optionnelle
  Future<List<AdModel>> search(String query, {String? city}) async {
    final all = await fetchActive();
    final q = query.trim().toLowerCase();
    return all.where((a) {
      final matchText = q.isEmpty ||
          a.title.toLowerCase().contains(q) ||
          a.description.toLowerCase().contains(q) ||
          a.category.toLowerCase().contains(q);
      final matchCity = city == null ||
          city.isEmpty ||
          city == 'Toutes les villes' ||
          a.location
              .toLowerCase()
              .contains(city.toLowerCase().split(' (').first);
      return matchText && matchCity;
    }).toList();
  }

  /// Change le statut d'une annonce (active / sold / occupied / unavailable)
  Future<String?> updateStatus(String adId, String status) async {
    try {
      await _db.collection('ads').doc(adId).update({'status': status});
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('updateStatus error: $e');
      return 'Impossible de changer le statut. Réessayez.';
    }
  }

  /// Supprime définitivement une annonce
  /// Met une annonce en ligne après un règlement sur le solde.
  ///
  /// Étape distincte de la création : l'annonce n'est déclarée payée
  /// qu'une fois le débit réellement encaissé, jamais avant.
  Future<String?> markPaidFromWallet(String adId) async {
    if (adId.isEmpty) return 'Annonce introuvable.';
    try {
      await _db.collection('ads').doc(adId).update({
        'payment_status': AdPayment.approved,
        'payment_method': 'wallet',
        'payment_approved_at': FieldValue.serverTimestamp(),
        'online_at': FieldValue.serverTimestamp(),
      });
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('markPaidFromWallet: $e');
      return 'Mise en ligne impossible.';
    }
  }

  /// Durée au-delà de laquelle une annonce jamais réglée est abandonnée.
  static const Duration kUnpaidAdLifetime = Duration(hours: 24);

  /// Supprime les annonces restées impayées plus de 24 heures.
  ///
  /// Sans cela, chaque publication abandonnée en cours de paiement
  /// resterait indéfiniment dans la file de l'administrateur et
  /// encombrerait la base pour rien.
  Future<int> purgeUnpaidAds() async {
    try {
      final limite = DateTime.now().subtract(kUnpaidAdLifetime);
      final snap = await _db
          .collection('ads')
          .where('payment_status', isEqualTo: AdPayment.pending)
          .get();
      var supprimees = 0;
      for (final d in snap.docs) {
        final ts = d.data()['created_at'];
        if (ts is! Timestamp) continue;
        if (ts.toDate().isAfter(limite)) continue;
        await deleteAd(d.id);
        supprimees++;
      }
      if (supprimees > 0) _cache = null;
      return supprimees;
    } catch (e) {
      if (kDebugMode) debugPrint('AdsService.purgeUnpaidAds: $e');
      return 0;
    }
  }

  Future<String?> deleteAd(String adId) async {
    try {
      await _db.collection('ads').doc(adId).delete();
      // Libérer les photos associées sur Storage (sans bloquer :
      // une suppression de fichier qui échoue n'annule pas l'opération).
      unawaited(StorageService.instance.deleteAdPhotos(adId));
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('deleteAd error: $e');
      return 'Impossible de supprimer l\'annonce. Réessayez.';
    }
  }

  /// Met à jour une annonce existante
  Future<String?> updateAd({
    required String adId,
    required String title,
    required String description,
    double? price,
    bool isNegotiable = false,
    bool isFree = false,
    required String category,
    required String location,
    List<String> photos = const [],
    List<String> photoHashes = const [],
    String currency = 'FC',
    String condition = '',
    String jobType = '',
    int positionsCount = 1,
    double? salaryMax,
    int quantity = 1,
  }) async {
    try {
      await _db.collection('ads').doc(adId).update({
        'photo_hashes': photoHashes,
        'title': title.trim(),
        'description': description.trim(),
        'price': price,
        'is_negotiable': isNegotiable,
        'is_free': isFree,
        'category': category,
        'location': location,
        'photos': photos,
        'image_url': photos.isNotEmpty ? photos.first : '',
        'currency': currency,
        'condition': condition,
        'job_type': jobType,
        'positions_count': positionsCount,
        'salary_max': salaryMax,
        'quantity': quantity,
      });
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('updateAd error: $e');
      return 'Erreur lors de la modification. Vérifiez votre connexion.';
    }
  }

  /// Annonces en vedette (top ads)
  Future<List<AdModel>> fetchFeatured() async {
    final all = await fetchActive();
    return all.where((a) => a.isTopAd).toList();
  }

  /// Annonces récentes (non top, ou toutes triées par date)
  Future<List<AdModel>> fetchRecent() async {
    final all = await fetchActive();
    return all.where((a) => !a.isTopAd).toList();
  }

  /// Annonces par catégorie
  Future<List<AdModel>> fetchByCategory(String category) async {
    final all = await fetchActive();
    return all.where((a) => a.category == category).toList();
  }

  /// Annonces similaires (même catégorie, id différent)
  Future<List<AdModel>> fetchSimilar(AdModel ad, {int limit = 6}) async {
    final all = await fetchActive();
    return all
        .where((a) => a.id != ad.id && a.category == ad.category)
        .take(limit)
        .toList();
  }

  // ─── Conversion Firestore → AdModel avec casting sécurisé ──────
  AdModel? _fromFirestore(String id, Map<String, dynamic> data) {
    try {
      final createdAt = data['created_at'];
      DateTime created;
      if (createdAt is Timestamp) {
        created = createdAt.toDate();
      } else {
        created = DateTime.now();
      }

      // L'ancienneté affichée part de la MISE EN LIGNE, pas du dépôt :
      // une annonce payante n'est visible qu'après validation du règlement,
      // il serait trompeur de la dater de sa soumission.
      DateTime online = created;
      for (final k in ['online_at', 'payment_approved_at']) {
        final v = data[k];
        if (v is Timestamp) {
          online = v.toDate();
          break;
        }
      }

      final rawPhotos = data['photos'];
      final photos = rawPhotos is List
          ? rawPhotos.whereType<String>().toList()
          : <String>[];

      final rawPrice = data['price'];
      double? price;
      if (rawPrice is num) price = rawPrice.toDouble();

      return AdModel(
        id: id,
        title: (data['title'] as String?) ?? 'Sans titre',
        price: price,
        isNegotiable: (data['is_negotiable'] as bool?) ?? false,
        isFree: (data['is_free'] as bool?) ?? false,
        location: (data['location'] as String?) ?? 'RD Congo',
        timeAgo: _timeAgo(online),
        imageUrl: (data['image_url'] as String?) ??
            (photos.isNotEmpty ? photos.first : ''),
        category: (data['category'] as String?) ?? 'Divers',
        isUrgent: (data['is_urgent'] as bool?) ?? false,
        isTopAd: (data['is_top_ad'] as bool?) ?? false,
        isVerified: (data['is_verified'] as bool?) ?? false,
        isAvailableOnline: (data['is_available_online'] as bool?) ?? false,
        sellerName: (data['seller_name'] as String?) ?? '',
        photos: photos,
        description: (data['description'] as String?) ?? '',
        sellerPhone: (data['seller_phone'] as String?) ?? '',
        paymentMethod: (data['payment_method'] as String?) ?? '',
        paymentPayerNumber: (data['payment_payer_number'] as String?) ?? '',
        paymentReference: (data['payment_reference'] as String?) ?? '',
        createdAt: created,
        userId: (data['user_id'] as String?) ?? '',
        status: (data['status'] as String?) ?? AdStatus.active,
        currency: (data['currency'] as String?) ?? 'FC',
        expiresAt: data['expires_at'] is Timestamp
            ? (data['expires_at'] as Timestamp).toDate()
            : created.add(const Duration(days: kAdValidityDays)),
        paymentStatus: (data['payment_status'] as String?) ?? AdPayment.free,
        condition: (data['condition'] as String?) ?? '',
        jobType: (data['job_type'] as String?) ?? '',
        positionsCount: (data['positions_count'] is num)
            ? (data['positions_count'] as num).toInt()
            : 1,
        salaryMax: (data['salary_max'] is num)
            ? (data['salary_max'] as num).toDouble()
            : null,
        quantity:
            (data['quantity'] is num) ? (data['quantity'] as num).toInt() : 1,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('AdsService parse error for $id: $e');
      return null;
    }
  }

  static String _timeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'à l\'instant';
    if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes}min';
    if (diff.inHours < 24) return 'il y a ${diff.inHours}h';
    if (diff.inDays < 30) return 'il y a ${diff.inDays}j';
    return 'il y a ${(diff.inDays / 30).floor()} mois';
  }

  /// Publie une nouvelle annonce dans Firestore.
  /// Retourne null si succès, sinon un message d'erreur.
  /// Réserve un identifiant d'annonce sans rien écrire : il sert à
  /// ranger les photos sur Storage avant la création du document.
  String newAdId() => _db.collection('ads').doc().id;

  Future<String?> publishAd({
    required String title,
    required String description,
    double? price,
    bool isNegotiable = false,
    bool isFree = false,
    required String category,
    required String location,
    required String sellerName,
    required String sellerPhone,
    required String userId,
    List<String> photos = const [],
    List<String> photoHashes = const [],
    String currency = 'FC',
    String paymentStatus = AdPayment.free,
    bool promoFree = false,
    String condition = '',
    String jobType = '',
    int positionsCount = 1,
    double? salaryMax,
    int quantity = 1,
    String? adId,
  }) async {
    try {
      final validityDays =
          (await SettingsService.instance.fetch()).adValidityDays;
      final ref = _db.collection('ads').doc(adId ?? newAdId());
      await ref.set({
        'title': title.trim(),
        'description': description.trim(),
        'price': price,
        'is_negotiable': isNegotiable,
        'is_free': isFree,
        'category': category,
        'location': location,
        'seller_name': sellerName,
        'seller_phone': sellerPhone,
        'user_id': userId,
        'photos': photos,
        'photo_hashes': photoHashes,
        'image_url': photos.isNotEmpty ? photos.first : '',
        'promo_free': promoFree,
        'is_urgent': false,
        'is_top_ad': false,
        'is_verified': false,
        'is_available_online': false,
        'status': AdStatus.active,
        'currency': currency,
        'payment_status': paymentStatus,
        // Date de mise en ligne : immediate si l'annonce est deja reglee
        // (gratuite ou payee sur le solde), sinon posee a la validation.
        if (paymentStatus != AdPayment.pending &&
            paymentStatus != AdPayment.reviewing)
          'online_at': FieldValue.serverTimestamp(),
        'condition': condition,
        'job_type': jobType,
        'positions_count': positionsCount,
        'salary_max': salaryMax,
        'quantity': quantity,
        'expires_at': Timestamp.fromDate(
            DateTime.now().add(Duration(days: validityDays))),
        'created_at': FieldValue.serverTimestamp(),
      });
      lastPublishedAdId = ref.id;
      // Invalider le cache pour que la nouvelle annonce apparaisse
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('publishAd error: $e');
      return 'Erreur lors de la publication. Vérifiez votre connexion.';
    }
  }
}
