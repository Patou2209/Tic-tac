import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import '../models/ad_model.dart';
import '../screens/detail_screen.dart';
import 'ads_service.dart';

/// Ouverture directe d'une annonce depuis un lien partagé.
///
/// Deux formes de liens sont reconnues :
///   • https://europe-west1-tic-tac-efc69.cloudfunctions.net/adPreview/`<id>`
///     — le lien public partagé sur WhatsApp. Si l'application est installée,
///       Android l'ouvre ici ; sinon le navigateur affiche la page d'aperçu
///       qui propose l'installation.
///   • `tictac://annonce/<id>` — schéma interne, utilisé par la page d'aperçu.
class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  /// Clé du navigateur racine : permet d'ouvrir un écran sans contexte local.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;
  bool _started = false;

  /// À appeler une seule fois, au démarrage de l'application.
  Future<void> init() async {
    if (_started) return;
    _started = true;
    try {
      // Lien ayant servi à lancer l'application (application fermée).
      final initial = await _appLinks.getInitialLink();
      if (initial != null) {
        // On laisse l'interface se construire avant de naviguer.
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _handle(initial));
      }
      // Liens reçus pendant que l'application tourne.
      _sub = _appLinks.uriLinkStream.listen(_handle, onError: (_) {});
    } catch (_) {
      // Un lien profond est un confort : son échec ne doit jamais empêcher
      // l'application de démarrer.
    }
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
    _started = false;
  }

  /// Extrait l'identifiant d'annonce d'une URL reconnue, sinon `null`.
  static String? adIdFrom(Uri uri) {
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (uri.scheme == 'tictac') {
      // `tictac://annonce/<id>` — l'hôte porte « annonce ».
      if (uri.host == 'annonce' && segs.isNotEmpty) return segs.last;
      if (segs.length >= 2 && segs.first == 'annonce') return segs.last;
      return segs.isNotEmpty ? segs.last : null;
    }
    final i = segs.indexOf('adPreview');
    if (i >= 0 && i + 1 < segs.length) return segs[i + 1];
    return null;
  }

  Future<void> _handle(Uri uri) async {
    final id = adIdFrom(uri);
    if (id == null || id.isEmpty) return;
    await openAd(id);
  }

  /// Ouvre la fiche d'une annonce à partir de son identifiant.
  Future<void> openAd(String adId) async {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    try {
      final AdModel? ad = await AdsService.instance.fetchById(adId);
      if (ad == null) {
        final ctx = navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            const SnackBar(
              content: Text('Cette annonce n\'est plus disponible.'),
            ),
          );
        }
        return;
      }
      await nav.push(MaterialPageRoute(builder: (_) => DetailScreen(ad: ad)));
    } catch (_) {
      // Lien invalide ou réseau indisponible : on reste sur l'écran courant.
    }
  }
}
