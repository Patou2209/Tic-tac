import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// Brouillon d'annonce conservé localement.
///
/// Objectif : si l'utilisateur quitte l'application (ou revient en arrière)
/// avant d'avoir terminé sa publication, il retrouve son formulaire tel
/// qu'il l'avait laissé — photos comprises — à sa prochaine ouverture.
class AdDraft {
  final Map<String, dynamic> fields;
  final List<Uint8List> photos;
  final DateTime savedAt;

  const AdDraft({
    required this.fields,
    required this.photos,
    required this.savedAt,
  });

  /// Titre lisible pour la boîte de dialogue de reprise.
  String get title {
    final t = (fields['title'] as String? ?? '').trim();
    return t.isEmpty ? 'Annonce sans titre' : t;
  }

  /// Un brouillon vide n'a pas à être proposé à l'utilisateur.
  bool get isEmpty =>
      photos.isEmpty &&
      (fields['title'] as String? ?? '').trim().isEmpty &&
      (fields['description'] as String? ?? '').trim().isEmpty &&
      (fields['price'] as String? ?? '').trim().isEmpty;
}

/// Sauvegarde et restauration du brouillon de publication.
///
/// Les photos sont encodées en base64 : volumineuses mais déjà compressées
/// par le sélecteur d'images (900 px, qualité 60), et limitées à 3.
class DraftService {
  DraftService._();
  static final DraftService instance = DraftService._();

  static const _kFields = 'ad_draft_fields';
  static const _kPhotos = 'ad_draft_photos';
  static const _kSavedAt = 'ad_draft_saved_at';

  /// Au-delà de ce délai le brouillon est considéré comme périmé.
  static const Duration _maxAge = Duration(days: 7);

  Future<void> save({
    required Map<String, dynamic> fields,
    required List<Uint8List> photos,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kFields, jsonEncode(fields));
      await prefs.setStringList(
        _kPhotos,
        photos.map(base64Encode).toList(),
      );
      await prefs.setString(_kSavedAt, DateTime.now().toIso8601String());
    } catch (_) {
      // Un brouillon est un confort : son échec ne doit jamais bloquer
      // l'utilisateur dans sa saisie.
    }
  }

  Future<AdDraft?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kFields);
      if (raw == null) return null;

      final savedRaw = prefs.getString(_kSavedAt);
      final savedAt = DateTime.tryParse(savedRaw ?? '') ?? DateTime.now();
      if (DateTime.now().difference(savedAt) > _maxAge) {
        await clear();
        return null;
      }

      final fields = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final photos = (prefs.getStringList(_kPhotos) ?? [])
          .map<Uint8List?>((s) {
            try {
              return base64Decode(s);
            } catch (_) {
              return null;
            }
          })
          .whereType<Uint8List>()
          .toList();

      final draft = AdDraft(fields: fields, photos: photos, savedAt: savedAt);
      if (draft.isEmpty) {
        await clear();
        return null;
      }
      return draft;
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasDraft() async => (await load()) != null;

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kFields);
      await prefs.remove(_kPhotos);
      await prefs.remove(_kSavedAt);
    } catch (_) {
      // Rien à faire : l'absence de brouillon est l'état recherché.
    }
  }
}
