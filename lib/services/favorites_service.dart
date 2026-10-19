import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ad_model.dart';
import 'ads_service.dart';

/// Gestion des favoris — stockés localement via shared_preferences.
/// ChangeNotifier pour rafraîchir les cœurs partout dans l'app.
class FavoritesService extends ChangeNotifier {
  FavoritesService._();
  static final FavoritesService instance = FavoritesService._();

  static const String _key = 'favorite_ad_ids';

  Set<String> _ids = {};
  bool _loaded = false;

  Set<String> get ids => _ids;

  /// À appeler au démarrage de l'app
  Future<void> init() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _ids = (prefs.getStringList(_key) ?? []).toSet();
      _loaded = true;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) debugPrint('FavoritesService.init error: $e');
    }
  }

  bool isFavorite(String adId) => _ids.contains(adId);

  Future<void> toggle(String adId) async {
    if (_ids.contains(adId)) {
      _ids.remove(adId);
    } else {
      _ids.add(adId);
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _ids.toList());
    } catch (e) {
      if (kDebugMode) debugPrint('FavoritesService.toggle error: $e');
    }
  }

  /// Récupère les annonces favorites complètes
  Future<List<AdModel>> fetchFavoriteAds() async {
    await init();
    if (_ids.isEmpty) return [];
    final all = await AdsService.instance.fetchAll();
    return all.where((a) => _ids.contains(a.id)).toList();
  }
}
