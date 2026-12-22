import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// Envoi des photos d'annonces vers Firebase Storage.
///
/// Les photos ne sont plus encodées en base64 dans Firestore : elles sont
/// déposées comme de vrais fichiers et seule leur URL publique est
/// enregistrée. Cela allège les documents, accélère le chargement de
/// l'accueil et permet aux réseaux sociaux d'afficher une vignette
/// lors du partage d'une annonce.
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  final FirebaseStorage _storage = FirebaseStorage.instance;

  /// Envoie les photos d'une annonce et retourne leurs URL publiques,
  /// dans le même ordre que [photos].
  ///
  /// [adId] sert à ranger les fichiers par annonce. Les entrées déjà
  /// sous forme d'URL (annonce modifiée) sont conservées telles quelles.
  Future<List<String>> uploadAdPhotos({
    required String adId,
    required List<Uint8List> photos,
    List<String> existingUrls = const [],
  }) async {
    final urls = <String>[];
    for (var i = 0; i < photos.length; i++) {
      // Photo inchangée lors d'une modification : on garde son URL.
      if (i < existingUrls.length && existingUrls[i].startsWith('http')) {
        urls.add(existingUrls[i]);
        continue;
      }
      final url = await _uploadOne(adId: adId, index: i, bytes: photos[i]);
      if (url != null) urls.add(url);
    }
    return urls;
  }

  Future<String?> _uploadOne({
    required String adId,
    required int index,
    required Uint8List bytes,
  }) async {
    try {
      // Le nom inclut l'empreinte : réenvoyer la même photo écrase le
      // fichier au lieu d'en accumuler des copies.
      final digest = sha256.convert(bytes).toString().substring(0, 16);
      final ref = _storage.ref('ads/$adId/${index}_$digest.jpg');
      await ref.putData(
        bytes,
        SettableMetadata(
          contentType: 'image/jpeg',
          // Les photos d'annonces ne changent jamais : cache long.
          cacheControl: 'public, max-age=31536000',
        ),
      );
      // URL directe storage.googleapis.com plutôt que getDownloadURL() :
      // elle porte les en-têtes CORS du bucket (affichage web) et reste
      // lisible par les robots sociaux pour l'aperçu de partage.
      return 'https://storage.googleapis.com/${ref.bucket}/${ref.fullPath}';
    } catch (e) {
      if (kDebugMode) debugPrint('StorageService upload error: $e');
      return null;
    }
  }

  /// Supprime les photos d'une annonce effacée (libère le stockage).
  /// Les erreurs sont ignorées : un fichier manquant n'est pas bloquant.
  Future<void> deleteAdPhotos(String adId) async {
    try {
      final list = await _storage.ref('ads/$adId').listAll();
      await Future.wait(list.items.map((r) => r.delete()));
    } catch (e) {
      if (kDebugMode) debugPrint('StorageService delete error: $e');
    }
  }

  /// Empreinte SHA-256 d'une photo, utilisée pour détecter les doublons
  /// entre annonces. Identique au calcul fait avant l'envoi.
  static String hashOf(Uint8List bytes) =>
      sha256.convert(bytes).toString();

  /// Vrai si la valeur stockée est une ancienne photo base64.
  static bool isLegacyDataUri(String value) => value.startsWith('data:');

  /// Décode une ancienne photo base64 (compatibilité avec les annonces
  /// publiées avant la migration vers Storage).
  static Uint8List? decodeLegacy(String dataUri) {
    try {
      final b64 = dataUri.split(',').last;
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }
}
