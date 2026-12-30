import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Paramètres globaux de l'application, configurables depuis le
/// dashboard admin. Stockés dans Firestore : settings/app.
/// Un pack de recharge : montant payé par l'utilisateur et bonus offert.
class TopUpPackConfig {
  final double amount;
  final double bonus;

  const TopUpPackConfig({required this.amount, this.bonus = 0});

  double get total => amount + bonus;

  static String _money(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  String get label => '${_money(amount)} \$';
  String get bonusLabel => bonus <= 0 ? '' : '+ ${_money(bonus)} \$ offert';
  String get totalLabel => '${_money(total)} \$';

  Map<String, dynamic> toMap() => {'amount': amount, 'bonus': bonus};

  static TopUpPackConfig? fromMap(dynamic v) {
    if (v is! Map) return null;
    final a = v['amount'];
    if (a is! num || a <= 0) return null;
    final b = v['bonus'];
    return TopUpPackConfig(
      amount: a.toDouble(),
      bonus: b is num && b > 0 ? b.toDouble() : 0,
    );
  }

  /// Lit la liste stockée dans Firestore ; retombe sur les packs par
  /// défaut si rien n'a encore été configuré.
  static List<TopUpPackConfig> listFrom(dynamic raw) {
    if (raw is! List) return kDefaultTopUpPacks;
    final list = raw
        .map(TopUpPackConfig.fromMap)
        .whereType<TopUpPackConfig>()
        .toList();
    if (list.isEmpty) return kDefaultTopUpPacks;
    list.sort((a, b) => a.amount.compareTo(b.amount));
    return list;
  }
}

/// Packs proposés tant que l'administrateur n'a rien personnalisé.
const List<TopUpPackConfig> kDefaultTopUpPacks = [
  TopUpPackConfig(amount: 2),
  TopUpPackConfig(amount: 5),
  TopUpPackConfig(amount: 10, bonus: 1),
  TopUpPackConfig(amount: 20, bonus: 3),
  TopUpPackConfig(amount: 50, bonus: 10),
  TopUpPackConfig(amount: 100, bonus: 25),
];

class AppSettings {
  final double adPriceFc;
  final double adPriceUsd;
  /// Annonces gratuites accordées à chaque période (après la 1re).
  final int freeAdsPerMonth;

  /// Annonces offertes à la création du compte (1re période).
  final int welcomeFreeAds;

  /// Durée d'une période de quota gratuit (jours), à partir de
  /// la date de création du compte.
  final int freeAdsPeriodDays;
  final String mpesaNumber;
  final String orangeNumber;
  final String airtelNumber;
  final double certPriceFc;
  final double certPriceUsd;
  final int adValidityDays;
  final String contactWhatsapp;
  final String contactAddress;
  final bool promoFreeAds;

  /// Affichage des publicités (bannière sponsorisée) sur l'accueil.
  final bool promotionsEnabled;

  /// Délai de défilement automatique entre deux publicités (secondes).
  final int promotionsRotationSeconds;

  /// Packs de recharge du portefeuille, configurés par l'administrateur.
  /// Chaque entrée : `montant` payé et `bonus` offert, en dollars.
  final List<TopUpPackConfig> topUpPacks;

  const AppSettings({
    this.adPriceFc = 5000,
    this.adPriceUsd = 2,
    this.freeAdsPerMonth = 2,
    this.welcomeFreeAds = 3,
    this.freeAdsPeriodDays = 30,
    this.mpesaNumber = '',
    this.orangeNumber = '',
    this.airtelNumber = '',
    this.certPriceFc = 25000,
    this.certPriceUsd = 10,
    this.adValidityDays = 30,
    this.contactWhatsapp = '',
    this.contactAddress = '',
    this.promoFreeAds = false,
    this.promotionsEnabled = true,
    this.promotionsRotationSeconds = 6,
    this.topUpPacks = kDefaultTopUpPacks,
  });

  factory AppSettings.fromMap(Map<String, dynamic> data) {
    double toD(dynamic v, double def) => v is num ? v.toDouble() : def;
    int toI(dynamic v, int def) => v is num ? v.toInt() : def;
    return AppSettings(
      adPriceFc: toD(data['ad_price_fc'], 5000),
      adPriceUsd: toD(data['ad_price_usd'], 2),
      freeAdsPerMonth: toI(data['free_ads_per_month'], 2),
      welcomeFreeAds: toI(data['welcome_free_ads'], 3),
      freeAdsPeriodDays: toI(data['free_ads_period_days'], 30),
      mpesaNumber: (data['mpesa_number'] as String?) ?? '',
      orangeNumber: (data['orange_number'] as String?) ?? '',
      airtelNumber: (data['airtel_number'] as String?) ?? '',
      certPriceFc: toD(data['cert_price_fc'], 25000),
      certPriceUsd: toD(data['cert_price_usd'], 10),
      adValidityDays: toI(data['ad_validity_days'], 30),
      contactWhatsapp: (data['contact_whatsapp'] as String?) ?? '',
      contactAddress: (data['contact_address'] as String?) ?? '',
      promoFreeAds: (data['promo_free_ads'] as bool?) ?? false,
      promotionsEnabled: (data['promotions_enabled'] as bool?) ?? true,
      promotionsRotationSeconds:
          toI(data['promotions_rotation_seconds'], 6),
      topUpPacks: TopUpPackConfig.listFrom(data['topup_packs']),
    );
  }

  Map<String, dynamic> toMap() => {
        'ad_price_fc': adPriceFc,
        'ad_price_usd': adPriceUsd,
        'free_ads_per_month': freeAdsPerMonth,
        'welcome_free_ads': welcomeFreeAds,
        'free_ads_period_days': freeAdsPeriodDays,
        'mpesa_number': mpesaNumber,
        'orange_number': orangeNumber,
        'airtel_number': airtelNumber,
        'cert_price_fc': certPriceFc,
        'cert_price_usd': certPriceUsd,
        'ad_validity_days': adValidityDays,
        'contact_whatsapp': contactWhatsapp,
        'contact_address': contactAddress,
        'promo_free_ads': promoFreeAds,
        'promotions_enabled': promotionsEnabled,
        'promotions_rotation_seconds': promotionsRotationSeconds,
        'topup_packs': topUpPacks.map((p) => p.toMap()).toList(),
      };

  String get priceDisplay {
    final fc = adPriceFc.toInt().toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
        );
    return '$fc FC (ou ${adPriceUsd.toStringAsFixed(adPriceUsd % 1 == 0 ? 0 : 2)} \$)';
  }

  String get certPriceDisplay {
    final fc = certPriceFc.toInt().toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
        );
    return '$fc FC (ou ${certPriceUsd.toStringAsFixed(certPriceUsd % 1 == 0 ? 0 : 2)} \$)';
  }
}

/// Méthodes de paiement Mobile Money disponibles.
class PaymentMethod {
  final String id;
  final String name;
  final String asset;

  const PaymentMethod(this.id, this.name, this.asset);

  static const mpesa =
      PaymentMethod('mpesa', 'M-Pesa', 'assets/images/mpesa.png');
  static const orange =
      PaymentMethod('orange', 'Orange Money', 'assets/images/orange_money.png');
  static const airtel =
      PaymentMethod('airtel', 'Airtel Money', 'assets/images/airtel_money.png');

  static const all = [mpesa, orange, airtel];

  static PaymentMethod byId(String id) =>
      all.firstWhere((m) => m.id == id, orElse: () => mpesa);
}

/// Service de lecture/écriture des paramètres de l'application.
class SettingsService {
  SettingsService._();
  static final SettingsService instance = SettingsService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  AppSettings? _cache;

  /// Charge les paramètres (avec cache mémoire).
  Future<AppSettings> fetch({bool forceRefresh = false}) async {
    if (_cache != null && !forceRefresh) return _cache!;
    try {
      final doc = await _db.collection('settings').doc('app').get();
      if (doc.exists && doc.data() != null) {
        _cache = AppSettings.fromMap(doc.data()!);
      } else {
        _cache = const AppSettings();
      }
      return _cache!;
    } catch (e) {
      if (kDebugMode) debugPrint('SettingsService.fetch error: $e');
      return _cache ?? const AppSettings();
    }
  }

  /// Sauvegarde les paramètres (admin uniquement).
  Future<String?> save(AppSettings settings) async {
    try {
      await _db
          .collection('settings')
          .doc('app')
          .set(settings.toMap(), SetOptions(merge: true));
      _cache = settings;
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('SettingsService.save error: $e');
      return 'Impossible d\'enregistrer les paramètres.';
    }
  }

  /// Numéro de l'opérateur donné, selon les paramètres.
  String numberFor(AppSettings s, String methodId) {
    switch (methodId) {
      case 'orange':
        return s.orangeNumber;
      case 'airtel':
        return s.airtelNumber;
      default:
        return s.mpesaNumber;
    }
  }
}
