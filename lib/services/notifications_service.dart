import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ad_model.dart';

/// Notifications administrateur : paiements en attente de validation.
/// Écoute Firestore en temps réel ; les notifications "lues" sont
/// mémorisées localement (shared_preferences).
class NotificationsService extends ChangeNotifier {
  NotificationsService._();
  static final NotificationsService instance = NotificationsService._();

  static const String _readKey = 'admin_read_notification_ids';

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  Set<String> _readIds = {};
  List<Map<String, dynamic>> _pending = [];
  bool _loadedReads = false;

  /// Paiements en attente (données brutes + id).
  List<Map<String, dynamic>> get pending => _pending;

  /// Nombre de notifications non lues.
  int get unreadCount =>
      _pending.where((p) => !_readIds.contains(_notifId(p))).length;

  bool isUnread(Map<String, dynamic> p) => !_readIds.contains(_notifId(p));

  /// Identifiant unique d'une notification : annonce + date de déclaration
  /// (une nouvelle déclaration sur la même annonce = nouvelle notification).
  String _notifId(Map<String, dynamic> p) {
    final declared = p['payment_declared_at'];
    final suffix =
        declared is Timestamp ? declared.millisecondsSinceEpoch.toString() : '';
    return '${p['id']}_$suffix';
  }

  /// Démarre l'écoute temps réel (à appeler quand un admin est connecté).
  Future<void> startWatching() async {
    if (_sub != null) return;
    await _loadReads();
    _sub = FirebaseFirestore.instance
        .collection('ads')
        .where('payment_status', isEqualTo: AdPayment.reviewing)
        .snapshots()
        .listen((snap) {
      _pending = snap.docs.map((d) {
        final data = d.data();
        data['id'] = d.id;
        return data;
      }).toList();
      // Plus récentes d'abord
      _pending.sort((a, b) {
        final ta = a['payment_declared_at'];
        final tb = b['payment_declared_at'];
        final da = ta is Timestamp ? ta.toDate() : DateTime(2000);
        final db = tb is Timestamp ? tb.toDate() : DateTime(2000);
        return db.compareTo(da);
      });
      notifyListeners();
    }, onError: (e) {
      if (kDebugMode) debugPrint('NotificationsService error: $e');
    });
  }

  /// Arrête l'écoute (déconnexion).
  void stopWatching() {
    _sub?.cancel();
    _sub = null;
    _pending = [];
    notifyListeners();
  }

  /// Marque toutes les notifications actuelles comme lues.
  Future<void> markAllRead() async {
    _readIds.addAll(_pending.map(_notifId));
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      // On ne garde que les ids encore utiles (éviter de grossir sans fin)
      final keep = _readIds.take(300).toList();
      await prefs.setStringList(_readKey, keep);
    } catch (_) {}
  }

  Future<void> _loadReads() async {
    if (_loadedReads) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _readIds = (prefs.getStringList(_readKey) ?? []).toSet();
      _loadedReads = true;
    } catch (_) {}
  }
}
