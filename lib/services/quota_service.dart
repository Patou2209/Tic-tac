import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/ad_model.dart';
import 'settings_service.dart';

/// État du quota d'annonces gratuites d'un utilisateur.
///
/// Règle : à la création du compte, [AppSettings.welcomeFreeAds] annonces
/// sont offertes (1re période). Ensuite, à chaque nouvelle période de
/// [AppSettings.freeAdsPeriodDays] jours (comptée depuis la création du
/// compte), l'utilisateur a droit à [AppSettings.freeAdsPerMonth] annonces
/// gratuites. Les annonces non utilisées ne sont pas reportées.
class FreeAdsQuota {
  final int periodIndex;
  final DateTime periodStart;
  final DateTime periodEnd;
  final int allowance;
  final int used;
  final bool promo;

  const FreeAdsQuota({
    required this.periodIndex,
    required this.periodStart,
    required this.periodEnd,
    required this.allowance,
    required this.used,
    this.promo = false,
  });

  /// 1re période : annonces de bienvenue.
  bool get isWelcome => periodIndex == 0;

  int get remaining => (allowance - used).clamp(0, allowance);

  /// Vrai si la prochaine annonce peut être publiée gratuitement.
  bool get canPublishFree => promo || remaining > 0;

  /// Jours restants avant le renouvellement du quota.
  int get daysUntilRenewal {
    final d = periodEnd.difference(DateTime.now());
    return d.isNegative ? 0 : (d.inHours / 24).ceil();
  }
}

class QuotaService {
  QuotaService._();
  static final QuotaService instance = QuotaService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const _fIndex = 'free_ads_period_index';
  static const _fUsed = 'free_ads_used';

  /// Calcule l'état du quota pour l'utilisateur connecté.
  Future<FreeAdsQuota> status() async {
    final settings = await SettingsService.instance.fetch();
    final user = FirebaseAuth.instance.currentUser;
    final periodDays =
        settings.freeAdsPeriodDays <= 0 ? 30 : settings.freeAdsPeriodDays;

    Map<String, dynamic>? profile;
    if (user != null) {
      try {
        profile = (await _db.collection('users').doc(user.uid).get()).data();
      } catch (e) {
        if (kDebugMode) debugPrint('QuotaService.status profile error: $e');
      }
    }

    final created = _accountCreation(profile, user);
    final now = DateTime.now();
    final elapsed = now.difference(created).inDays;
    final index = elapsed < 0 ? 0 : elapsed ~/ periodDays;
    final start = created.add(Duration(days: index * periodDays));
    final end = start.add(Duration(days: periodDays));
    final allowance =
        index == 0 ? settings.welcomeFreeAds : settings.freeAdsPerMonth;

    int used = 0;
    if (user != null) {
      final storedIndex = profile?[_fIndex];
      if (storedIndex is num) {
        used = storedIndex.toInt() == index
            ? ((profile?[_fUsed] as num?)?.toInt() ?? 0)
            : 0;
      } else {
        // Compte antérieur au compteur : on compte les annonces
        // gratuites publiées depuis le début de la période.
        used = await _countLegacy(user.uid, start);
      }
    }

    return FreeAdsQuota(
      periodIndex: index,
      periodStart: start,
      periodEnd: end,
      allowance: allowance < 0 ? 0 : allowance,
      used: used,
      promo: settings.promoFreeAds,
    );
  }

  /// Consomme une annonce gratuite du quota de la période en cours.
  Future<void> consumeOne(FreeAdsQuota quota) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await _db.collection('users').doc(user.uid).set({
        _fIndex: quota.periodIndex,
        _fUsed: quota.used + 1,
      }, SetOptions(merge: true));
    } catch (e) {
      if (kDebugMode) debugPrint('QuotaService.consumeOne error: $e');
    }
  }

  DateTime _accountCreation(Map<String, dynamic>? profile, User? user) {
    final ts = profile?['created_at'];
    if (ts is Timestamp) return ts.toDate();
    return user?.metadata.creationTime ?? DateTime.now();
  }

  Future<int> _countLegacy(String uid, DateTime since) async {
    try {
      final snap =
          await _db.collection('ads').where('user_id', isEqualTo: uid).get();
      var count = 0;
      for (final d in snap.docs) {
        final data = d.data();
        final ts = data['created_at'];
        final free = (data['payment_status'] as String?) == AdPayment.free;
        if (free &&
            data['promo_free'] != true &&
            ts is Timestamp &&
            !ts.toDate().isBefore(since)) {
          count++;
        }
      }
      return count;
    } catch (e) {
      if (kDebugMode) debugPrint('QuotaService._countLegacy error: $e');
      return 0;
    }
  }
}
