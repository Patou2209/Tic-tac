import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Publicité (bannière sponsorisée) affichée sur l'accueil.
/// Créée et configurée par les administrateurs.
/// Stockée dans Firestore : collection `promotions`.
class Promotion {
  final String id;
  final String title;
  final String subtitle;

  /// Image en data URI base64 (comme les photos d'annonces).
  final String image;

  /// Lien ouvert au clic : URL https://… ou numéro WhatsApp. Optionnel.
  final String link;

  /// Libellé du bouton (ex : « Découvrir »).
  final String ctaLabel;

  /// Couleur de fond (ARGB) utilisée sans image.
  final int colorValue;
  final bool active;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final int order;

  const Promotion({
    this.id = '',
    required this.title,
    this.subtitle = '',
    this.image = '',
    this.link = '',
    this.ctaLabel = '',
    this.colorValue = 0xFF1565C0,
    this.active = true,
    this.startsAt,
    this.endsAt,
    this.order = 0,
  });

  /// Visible maintenant : active et dans sa période de diffusion.
  bool get isLive {
    if (!active) return false;
    final now = DateTime.now();
    if (startsAt != null && now.isBefore(startsAt!)) return false;
    if (endsAt != null && now.isAfter(endsAt!)) return false;
    return true;
  }

  String get statusLabel {
    if (!active) return 'Désactivée';
    final now = DateTime.now();
    if (startsAt != null && now.isBefore(startsAt!)) return 'Programmée';
    if (endsAt != null && now.isAfter(endsAt!)) return 'Terminée';
    return 'En ligne';
  }

  factory Promotion.fromMap(String id, Map<String, dynamic> d) {
    DateTime? date(dynamic v) => v is Timestamp ? v.toDate() : null;
    return Promotion(
      id: id,
      title: (d['title'] as String?) ?? '',
      subtitle: (d['subtitle'] as String?) ?? '',
      image: (d['image'] as String?) ?? '',
      link: (d['link'] as String?) ?? '',
      ctaLabel: (d['cta_label'] as String?) ?? '',
      colorValue:
          (d['color'] is num) ? (d['color'] as num).toInt() : 0xFF1565C0,
      active: (d['active'] as bool?) ?? true,
      startsAt: date(d['starts_at']),
      endsAt: date(d['ends_at']),
      order: (d['order'] is num) ? (d['order'] as num).toInt() : 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title.trim(),
        'subtitle': subtitle.trim(),
        'image': image,
        'link': link.trim(),
        'cta_label': ctaLabel.trim(),
        'color': colorValue,
        'active': active,
        'starts_at': startsAt == null ? null : Timestamp.fromDate(startsAt!),
        'ends_at': endsAt == null ? null : Timestamp.fromDate(endsAt!),
        'order': order,
      };
}

class PromotionsService {
  PromotionsService._();
  static final PromotionsService instance = PromotionsService._();

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('promotions');

  /// Toutes les publicités (admin), triées par ordre d'affichage.
  Future<List<Promotion>> fetchAll() async {
    final snap = await _col.get();
    final list =
        snap.docs.map((d) => Promotion.fromMap(d.id, d.data())).toList();
    list.sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  /// Publicités visibles maintenant sur l'accueil.
  Future<List<Promotion>> fetchLive() async {
    try {
      final all = await fetchAll();
      return all.where((p) => p.isLive).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('PromotionsService.fetchLive error: $e');
      return [];
    }
  }

  Future<String?> save(Promotion p) async {
    try {
      if (p.id.isEmpty) {
        await _col.add({
          ...p.toMap(),
          'created_at': FieldValue.serverTimestamp(),
        });
      } else {
        await _col.doc(p.id).set(p.toMap(), SetOptions(merge: true));
      }
      return null;
    } on FirebaseException catch (e) {
      if (kDebugMode) debugPrint('PromotionsService.save error: $e');
      if (e.code == 'permission-denied') {
        return 'Accès refusé par Firestore : publiez les règles de la '
            'collection « promotions » (voir firestore.rules).';
      }
      return 'Impossible d\'enregistrer la publicité (${e.code}).';
    } catch (e) {
      if (kDebugMode) debugPrint('PromotionsService.save error: $e');
      return 'Impossible d\'enregistrer la publicité. Réessayez.';
    }
  }

  Future<String?> setActive(String id, bool active) async {
    try {
      await _col.doc(id).update({'active': active});
      return null;
    } catch (e) {
      return 'Impossible de modifier la publicité.';
    }
  }

  Future<String?> delete(String id) async {
    try {
      await _col.doc(id).delete();
      return null;
    } catch (e) {
      return 'Impossible de supprimer la publicité.';
    }
  }
}
