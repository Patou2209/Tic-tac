import 'package:flutter/material.dart';

/// Statuts possibles d'une annonce
class AdStatus {
  static const String active = 'active';
  static const String sold = 'sold';
  static const String occupied = 'occupied';
  static const String unavailable = 'unavailable';

  static String label(String status) {
    switch (status) {
      case sold:
        return 'Vendu';
      case occupied:
        return 'Occupé';
      case unavailable:
        return 'Indisponible';
      default:
        return 'Actif';
    }
  }
}

/// Statuts de paiement d'une annonce
class AdPayment {
  /// Publiée gratuitement (dans le quota mensuel)
  static const String free = 'free';

  /// En attente de paiement par l'utilisateur
  static const String pending = 'pending';

  /// Paiement déclaré, en attente de validation par l'admin
  static const String reviewing = 'reviewing';

  /// Paiement validé par l'admin
  static const String approved = 'approved';

  static String label(String s) {
    switch (s) {
      case pending:
        return 'En attente de paiement';
      case reviewing:
        return 'Paiement en validation';
      case approved:
        return 'Paiement validé';
      default:
        return 'Gratuite';
    }
  }
}

/// Durée de validité par défaut d'une annonce (repli si `expires_at`
/// manque). La durée réelle est configurable par l'admin.
const int kAdValidityDays = 30;

class AdModel {
  final String id;
  final String title;
  final double? price;
  final bool isNegotiable;
  final bool isFree;
  final String location;
  final String timeAgo;
  final String imageUrl;
  final String category;
  final bool isUrgent;
  final bool isTopAd;
  final bool isVerified;
  final bool isAvailableOnline;
  final String sellerName;
  final List<String> photos;
  final String description;
  final String sellerPhone;
  final DateTime createdAt;
  final String userId;
  final String status;
  final String currency; // 'FC' ou 'USD'
  final DateTime expiresAt;
  final String paymentStatus; // free | pending | reviewing | approved

  /// Opérateur Mobile Money déclaré par l'annonceur (mpesa|orange|airtel).
  final String paymentMethod;

  /// Numéro depuis lequel l'annonceur déclare avoir payé.
  final String paymentPayerNumber;

  /// Référence de transaction saisie par l'annonceur.
  final String paymentReference;
  final String condition; // '' | 'neuf' | 'occasion' (Vehicules)
  final String jobType; // '' | 'presentiel' | 'distance' | 'hybride' (Emploi)
  final int positionsCount; // nombre de postes (Emploi)
  final double? salaryMax; // salaire max (Emploi, plage: price = min)
  final int quantity; // quantite disponible (Electronique, Maison & Jardin, Bureaux)

  AdModel({
    required this.id,
    required this.title,
    this.price,
    this.isNegotiable = false,
    this.isFree = false,
    required this.location,
    required this.timeAgo,
    required this.imageUrl,
    required this.category,
    this.isUrgent = false,
    this.isTopAd = false,
    this.isVerified = false,
    this.isAvailableOnline = false,
    this.sellerName = '',
    this.photos = const [],
    this.description = '',
    this.sellerPhone = '',
    DateTime? createdAt,
    this.userId = '',
    this.status = AdStatus.active,
    this.currency = 'FC',
    DateTime? expiresAt,
    this.paymentStatus = AdPayment.free,
    this.paymentMethod = '',
    this.paymentPayerNumber = '',
    this.paymentReference = '',
    this.condition = '',
    this.jobType = '',
    this.positionsCount = 1,
    this.salaryMax,
    this.quantity = 1,
  })  : createdAt = createdAt ?? DateTime.now(),
        expiresAt = expiresAt ??
            (createdAt ?? DateTime.now())
                .add(const Duration(days: kAdValidityDays));

  bool get isActive => status == AdStatus.active;
  String get statusLabel => AdStatus.label(status);

  /// Annonce expirée (durée de validité dépassée)
  bool get isExpired => DateTime.now().isAfter(expiresAt);

  /// Paiement OK (gratuite ou validée par l'admin)
  bool get isPaid =>
      paymentStatus == AdPayment.free || paymentStatus == AdPayment.approved;

  /// Visible en ligne pour le public : l'annonce doit être active, non
  /// expirée, et son paiement réglé — gratuite dans le quota offert, ou
  /// validée par l'administration après vérification du Mobile Money.
  bool get isOnline => isActive && !isExpired && isPaid;

  /// Annonce créée mais pas encore visible : l'annonceur doit régler
  /// son paiement, ou attendre la validation de l'administration.
  bool get awaitsPayment =>
      paymentStatus == AdPayment.pending ||
      paymentStatus == AdPayment.reviewing;

  /// Jours restants avant expiration (0 si expirée)
  int get daysLeft {
    final d = expiresAt.difference(DateTime.now()).inDays;
    return d < 0 ? 0 : d;
  }

  String get paymentLabel => AdPayment.label(paymentStatus);

  /// Libelle du type d'emploi
  String get jobTypeLabel {
    switch (jobType) {
      case 'presentiel':
        return 'Présentiel';
      case 'distance':
        return 'À distance';
      case 'hybride':
        return 'Hybride';
      default:
        return '';
    }
  }

  /// Libelle de l'etat (Vehicules)
  String get conditionLabel {
    switch (condition) {
      case 'neuf':
        return 'Neuf';
      case 'occasion':
        return 'Occasion';
      default:
        return '';
    }
  }

  static String _fmt(double v) => v.toInt().toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]}.',
      );

  String get priceDisplay {
    if (isFree) return 'Gratuit';
    if (isNegotiable) return 'À négocier';
    // Emploi : plage de salaire (ex. 100 - 120 \$)
    if (salaryMax != null && price != null && salaryMax! > price!) {
      final unit = currency == 'USD' ? '\$' : 'FC';
      return '${_fmt(price!)} - ${_fmt(salaryMax!)} $unit';
    }
    if (price != null) {
      // Format: 1.500.000 FC  ou  1.500 \$
      final formatted = price!.toInt().toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]}.',
      );
      return currency == 'USD' ? '$formatted \$' : '$formatted FC';
    }
    return 'Prix non précisé';
  }
}

class CategoryModel {
  final String id;
  final String name;
  final IconData icon;
  final int count;
  final int colorValue;

  const CategoryModel({
    required this.id,
    required this.name,
    required this.icon,
    required this.count,
    required this.colorValue,
  });
}

// ─── Villes RDC ────────────────────────────────────────────────────────────────
const String kDefaultCountry = 'RD Congo';
const String kDefaultCity    = 'Kinshasa';

const List<Map<String, dynamic>> rdcProvinces = [
  {
    'province': 'Kinshasa',
    'villes': ['Kinshasa', 'Ngaliema', 'Gombe', 'Limete', 'Ndjili', 'Kasa-Vubu', 'Barumbu', 'Masina'],
  },
  {
    'province': 'Kongo-Central',
    'villes': ['Matadi', 'Boma', 'Moanda', 'Mbanza-Ngungu'],
  },
  {
    'province': 'Lualaba',
    'villes': ['Kolwezi', 'Likasi', 'Fungurume'],
  },
  {
    'province': 'Haut-Katanga',
    'villes': ['Lubumbashi', 'Kipushi', 'Sakania'],
  },
  {
    'province': 'Kasaï-Central',
    'villes': ['Kananga', 'Tshikapa'],
  },
  {
    'province': 'Nord-Kivu',
    'villes': ['Goma', 'Butembo', 'Beni'],
  },
  {
    'province': 'Sud-Kivu',
    'villes': ['Bukavu', 'Uvira', 'Baraka'],
  },
  {
    'province': 'Maniema',
    'villes': ['Kindu'],
  },
  {
    'province': 'Équateur',
    'villes': ['Mbandaka'],
  },
];

// Toutes les villes à plat pour le dropdown simple
const List<String> rdcCities = [
  'Kinshasa',
  'Gombe (Kinshasa)',
  'Ngaliema (Kinshasa)',
  'Limete (Kinshasa)',
  'Ndjili (Kinshasa)',
  'Masina (Kinshasa)',
  'Kasa-Vubu (Kinshasa)',
  'Lubumbashi',
  'Goma',
  'Bukavu',
  'Matadi',
  'Kolwezi',
  'Kananga',
  'Butembo',
  'Boma',
  'Likasi',
  'Kindu',
  'Mbandaka',
];

// ─── Catégories ────────────────────────────────────────────────────────────────
final List<CategoryModel> sampleCategories = [
  const CategoryModel(id: 'auto',        name: 'Véhicules',        icon: Icons.directions_car,   count: 3240,  colorValue: 0xFF1565C0),
  const CategoryModel(id: 'property',    name: 'Immobilier',       icon: Icons.home_work,         count: 2180,  colorValue: 0xFF6A1B9A),
  const CategoryModel(id: 'jobs',        name: 'Emploi',           icon: Icons.work_outline,      count: 1560,  colorValue: 0xFF00838F),
  const CategoryModel(id: 'electronics', name: 'Électronique',     icon: Icons.devices,           count: 4870,  colorValue: 0xFF1B5E20),
  const CategoryModel(id: 'home',        name: 'Maison & Jardin',  icon: Icons.chair_outlined,    count: 2130,  colorValue: 0xFFE65100),
  const CategoryModel(id: 'fashion',     name: 'Mode',             icon: Icons.checkroom,         count: 3200,  colorValue: 0xFFAD1457),
  const CategoryModel(id: 'pets',        name: 'Animaux',          icon: Icons.pets,              count: 640,   colorValue: 0xFF4E342E),
  const CategoryModel(id: 'sports',      name: 'Sports & Loisirs', icon: Icons.sports_soccer,     count: 980,   colorValue: 0xFF558B2F),
  const CategoryModel(id: 'baby',        name: 'Bébé & Enfant',   icon: Icons.child_care,        count: 870,   colorValue: 0xFF0277BD),
  const CategoryModel(id: 'services',    name: 'Services',         icon: Icons.handyman,          count: 2780,  colorValue: 0xFF37474F),
  const CategoryModel(id: 'office',      name: 'Bureaux',          icon: Icons.business_center,   count: 0,     colorValue: 0xFF283593),
  const CategoryModel(id: 'appliances',  name: 'Électroménager',  icon: Icons.kitchen_outlined,  count: 0,     colorValue: 0xFF00695C),
  const CategoryModel(id: 'others',      name: 'Autres',           icon: Icons.category_outlined, count: 0,     colorValue: 0xFF5D4037),
];

// ─── Annonces en vedette — réalistes RDC ───────────────────────────────────────
final List<AdModel> sampleFeaturedAds = [
  AdModel(
    id: 'f1',
    title: 'Toyota Land Cruiser V8 2018 — Bien entretenu',
    price: 42000000,
    location: 'Kinshasa, Ngaliema',
    timeAgo: 'il y a 3h',
    imageUrl: 'https://images.unsplash.com/photo-1533473359331-0135ef1b58bf?w=500&q=80',
    category: 'Véhicules',
    isTopAd: true,
    isVerified: true,
    sellerName: 'Jean-Pierre M.',
  ),
  AdModel(
    id: 'f2',
    title: 'iPhone 14 Pro 128GB — Neuf, boîte scellée',
    price: 1850000,
    location: 'Kinshasa, Gombe',
    timeAgo: 'il y a 5h',
    imageUrl: 'https://images.unsplash.com/photo-1678685888221-cda773a3dcdb?w=500&q=80',
    category: 'Électronique',
    isTopAd: true,
    sellerName: 'TechShop Kinshasa',
  ),
  AdModel(
    id: 'f3',
    title: 'Villa 5 chambres à vendre — Ma Campagne',
    price: 280000000,
    location: 'Kinshasa, Ma Campagne',
    timeAgo: 'il y a 1j',
    imageUrl: 'https://images.unsplash.com/photo-1600585154526-990dced4db0d?w=500&q=80',
    category: 'Immobilier',
    isTopAd: true,
    isVerified: true,
    sellerName: 'Immo Congo',
  ),
  AdModel(
    id: 'f4',
    title: 'Samsung Galaxy S23 — 256GB, état impeccable',
    price: 1200000,
    location: 'Lubumbashi, Centre',
    timeAgo: 'il y a 2h',
    imageUrl: 'https://images.unsplash.com/photo-1610945415295-d9bbf067e59c?w=500&q=80',
    category: 'Électronique',
    sellerName: 'Patrick K.',
  ),
];

// ─── Annonces récentes — réalistes RDC ────────────────────────────────────────
final List<AdModel> sampleRecentAds = [
  AdModel(
    id: 'r1',
    title: 'Salon complet 7 places — Cuir, très bon état',
    price: 450000,
    location: 'Kinshasa, Limete',
    timeAgo: 'il y a 20min',
    imageUrl: 'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=400&q=80',
    category: 'Maison & Jardin',
    isUrgent: true,
    sellerName: 'Astrid N.',
  ),
  AdModel(
    id: 'r2',
    title: 'Robe wax de soirée — Taille 42, neuve',
    price: 85000,
    location: 'Kinshasa, Kasa-Vubu',
    timeAgo: 'il y a 45min',
    imageUrl: 'https://images.unsplash.com/photo-1594938298603-c8148c4b4fb8?w=400&q=80',
    category: 'Mode',
    sellerName: 'Marie-Louise B.',
  ),
  AdModel(
    id: 'r3',
    title: 'Berger Allemand 3 mois — Vacciné, vermifugé',
    price: 300000,
    location: 'Kinshasa, Ngaliema',
    timeAgo: 'il y a 1h',
    imageUrl: 'https://images.unsplash.com/photo-1605568427561-40dd23c2acea?w=400&q=80',
    category: 'Animaux',
    isVerified: true,
    sellerName: 'Christian L.',
  ),
  AdModel(
    id: 'r4',
    title: 'Comptable senior recherché — CDI, Gombe',
    price: 1500000,
    location: 'Kinshasa, Gombe',
    timeAgo: 'il y a 2h',
    imageUrl: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=400&q=80',
    category: 'Emploi',
    isAvailableOnline: true,
    sellerName: 'Cabinet RH Congo',
  ),
  AdModel(
    id: 'r5',
    title: 'Génératrice 10 KVA — Honda, peu utilisée',
    price: 3200000,
    location: 'Kinshasa, Masina',
    timeAgo: 'il y a 3h',
    imageUrl: 'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=400&q=80',
    category: 'Maison & Jardin',
    isUrgent: true,
    sellerName: 'Électro Market',
  ),
  AdModel(
    id: 'r6',
    title: 'MacBook Air M2 — 256GB, comme neuf',
    price: 2800000,
    location: 'Goma, Centre',
    timeAgo: 'il y a 5h',
    imageUrl: 'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=400&q=80',
    category: 'Électronique',
    isTopAd: true,
    isVerified: true,
    sellerName: 'Digital Goma',
  ),
];
