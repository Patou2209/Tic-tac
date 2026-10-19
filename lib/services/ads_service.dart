import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/ad_model.dart';

/// Service de chargement des annonces depuis Firestore.
/// Requêtes simples (sans orderBy composé) + tri en mémoire
/// pour éviter les index composites.
class AdsService {
  AdsService._();
  static final AdsService instance = AdsService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  List<AdModel>? _cache;

  /// Charge toutes les annonces actives (avec cache mémoire).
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

  /// Annonces en vedette (top ads)
  Future<List<AdModel>> fetchFeatured() async {
    final all = await fetchAll();
    return all.where((a) => a.isTopAd).toList();
  }

  /// Annonces récentes (non top, ou toutes triées par date)
  Future<List<AdModel>> fetchRecent() async {
    final all = await fetchAll();
    return all.where((a) => !a.isTopAd).toList();
  }

  /// Annonces par catégorie
  Future<List<AdModel>> fetchByCategory(String category) async {
    final all = await fetchAll();
    return all.where((a) => a.category == category).toList();
  }

  /// Annonces similaires (même catégorie, id différent)
  Future<List<AdModel>> fetchSimilar(AdModel ad, {int limit = 6}) async {
    final all = await fetchAll();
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
        timeAgo: _timeAgo(created),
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
        createdAt: created,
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
  }) async {
    try {
      await _db.collection('ads').add({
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
        'image_url': photos.isNotEmpty ? photos.first : '',
        'is_urgent': false,
        'is_top_ad': false,
        'is_verified': false,
        'is_available_online': false,
        'created_at': FieldValue.serverTimestamp(),
      });
      // Invalider le cache pour que la nouvelle annonce apparaisse
      _cache = null;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('publishAd error: $e');
      return 'Erreur lors de la publication. Vérifiez votre connexion.';
    }
  }
}
