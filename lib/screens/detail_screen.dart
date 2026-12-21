import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../services/auth_service.dart';
import '../services/favorites_service.dart';
import '../services/settings_service.dart';
import '../widgets/ad_image.dart';
import '../widgets/safety_tips.dart';
import 'seller_profile_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// ─── Extra photos pour le carrousel ────────────────────────────────────────────
List<String> _buildPhotoUrls(AdModel ad) {
  // Priorité aux photos Firestore de l'annonce
  if (ad.photos.length > 1) return ad.photos;
  // Sinon on complète avec des photos de la même catégorie
  final pools = <String, List<String>>{
    'Véhicules': [
      'https://images.unsplash.com/photo-1533473359331-0135ef1b58bf?w=800&q=85',
      'https://images.unsplash.com/photo-1494976388531-d1058494cdd8?w=800&q=85',
      'https://images.unsplash.com/photo-1552519507-da3b142c6e3d?w=800&q=85',
      'https://images.unsplash.com/photo-1541348263662-e068662d82af?w=800&q=85',
    ],
    'Électronique': [
      'https://images.unsplash.com/photo-1678685888221-cda773a3dcdb?w=800&q=85',
      'https://images.unsplash.com/photo-1610945415295-d9bbf067e59c?w=800&q=85',
      'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=800&q=85',
      'https://images.unsplash.com/photo-1555664424-778a1e5e1b48?w=800&q=85',
    ],
    'Immobilier': [
      'https://images.unsplash.com/photo-1600585154526-990dced4db0d?w=800&q=85',
      'https://images.unsplash.com/photo-1560448204-e02f11c3d0e2?w=800&q=85',
      'https://images.unsplash.com/photo-1506905925346-21bda4d32df4?w=800&q=85',
      'https://images.unsplash.com/photo-1512917774080-9991f1c4c750?w=800&q=85',
    ],
    'Maison & Jardin': [
      'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=800&q=85',
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=800&q=85',
      'https://images.unsplash.com/photo-1484101403633-562f891dc89a?w=800&q=85',
    ],
    'Mode': [
      'https://images.unsplash.com/photo-1594938298603-c8148c4b4fb8?w=800&q=85',
      'https://images.unsplash.com/photo-1515886657613-9f3515b0c78f?w=800&q=85',
      'https://images.unsplash.com/photo-1483985988355-763728e1935b?w=800&q=85',
    ],
    'Animaux': [
      'https://images.unsplash.com/photo-1605568427561-40dd23c2acea?w=800&q=85',
      'https://images.unsplash.com/photo-1587300003388-59208cc962cb?w=800&q=85',
      'https://images.unsplash.com/photo-1548199973-03cce0bbc87b?w=800&q=85',
    ],
  };

  final extras = pools[ad.category] ?? [ad.imageUrl];
  final all = <String>[ad.imageUrl];
  for (final url in extras) {
    if (url != ad.imageUrl && all.length < 4) all.add(url);
  }
  return all;
}

// ════════════════════════════════════════════════════════════════════════════════
//  DETAIL SCREEN
// ════════════════════════════════════════════════════════════════════════════════
class DetailScreen extends StatefulWidget {
  final AdModel ad;
  const DetailScreen({super.key, required this.ad});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late final List<String> _photos;
  List<AdModel> _similar = [];
  final PageController _photoController = PageController();
  int _currentPhoto = 0;
  int _sellerAdsCount = 0;
  bool _sellerCertified = false;
  String _sellerMemberSince = '';

  bool get _isJobAd => widget.ad.category == 'Emploi';
  String get _sellerWord => _isJobAd ? 'Recruteur' : 'Vendeur';

  bool get _isFav => FavoritesService.instance.isFavorite(widget.ad.id);

  /// Ajoute/retire des favoris (indisponible pour les administrateurs).
  void _toggleFavorite() {
    if (AuthService.instance.isAdminSync) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Un compte administrateur n\'a pas de favoris.'),
          backgroundColor: AppColors.accentOrange,
        ),
      );
      return;
    }
    FavoritesService.instance.toggle(widget.ad.id);
  }

  @override
  void initState() {
    super.initState();
    _photos = _buildPhotoUrls(widget.ad);
    _loadSimilar();
    _loadSellerInfo();
    FavoritesService.instance.addListener(_onFavChanged);
  }

  void _onFavChanged() {
    if (mounted) setState(() {});
  }

  /// Charge les vraies infos du vendeur : nb d'annonces en ligne,
  /// certification et anciennete.
  Future<void> _loadSellerInfo() async {
    final ad = widget.ad;
    int count = 0;
    bool certified = false;
    String since = '';
    try {
      final all = await AdsService.instance.fetchAll();
      count = all.where((a) {
        if (!a.isOnline) return false;
        if (ad.userId.isNotEmpty) return a.userId == ad.userId;
        return a.sellerName == ad.sellerName;
      }).length;
      if (ad.userId.isNotEmpty) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(ad.userId)
            .get();
        certified = (doc.data()?['is_certified'] as bool?) ?? false;
        final created = doc.data()?['created_at'];
        if (created is Timestamp) {
          final d = created.toDate();
          since = '${d.month.toString().padLeft(2, '0')}/${d.year}';
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _sellerAdsCount = count;
      _sellerCertified = certified;
      _sellerMemberSince = since;
    });
  }

  void _openSellerProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => SellerProfileScreen(ad: widget.ad)),
    );
  }

  Future<void> _loadSimilar() async {
    try {
      final sims = await AdsService.instance.fetchSimilar(widget.ad);
      if (mounted) setState(() => _similar = sims);
    } catch (_) {
      if (mounted) setState(() => _similar = []);
    }
  }

  @override
  void dispose() {
    FavoritesService.instance.removeListener(_onFavChanged);
    _photoController.dispose();
    super.dispose();
  }

  // ─── helpers ───────────────────────────────────────────────────
  Color get _catColor {
    final cat = sampleCategories.firstWhere(
      (c) => c.name == widget.ad.category,
      orElse: () => sampleCategories.first,
    );
    return Color(cat.colorValue);
  }

  IconData get _catIcon {
    final cat = sampleCategories.firstWhere(
      (c) => c.name == widget.ad.category,
      orElse: () => sampleCategories.first,
    );
    return cat.icon;
  }

  // ─── root ──────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            _buildSliverAppBar(ad),
            if (!ad.isActive)
              SliverToBoxAdapter(child: _buildStatusBanner(ad)),
            SliverToBoxAdapter(child: _buildBody(ad)),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: _buildBottomCTAs(ad),
      ),
    );
  }

  // ─── Bandeau de statut (annonce non active) ─────────────────────
  Widget _buildStatusBanner(AdModel ad) {
    final Color color;
    final IconData icon;
    switch (ad.status) {
      case AdStatus.sold:
        color = Colors.blueGrey;
        icon = Icons.sell_rounded;
        break;
      case AdStatus.occupied:
        color = AppColors.accentOrange;
        icon = Icons.lock_clock_rounded;
        break;
      default:
        color = Colors.red;
        icon = Icons.block_rounded;
    }
    return Container(
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Cette annonce est marquée « ${ad.statusLabel} » par le vendeur.',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  // ─── SliverAppBar with photo carousel ──────────────────────────
  Widget _buildSliverAppBar(AdModel ad) {
    return SliverAppBar(
      expandedHeight: 300,
      pinned: true,
      stretch: true,
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      leading: Padding(
        padding: const EdgeInsets.all(8),
        child: _CircleAction(
          icon: Icons.arrow_back_ios_new_rounded,
          onTap: () => Navigator.of(context).pop(),
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: _CircleAction(
            icon: _isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            iconColor: _isFav ? Colors.red : Colors.white,
            onTap: _toggleFavorite,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: _CircleAction(
            icon: Icons.share_outlined,
            onTap: _share,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8, right: 8, bottom: 8),
          child: _CircleAction(
            icon: Icons.more_vert_rounded,
            onTap: _showReportSheet,
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        background: Stack(
          fit: StackFit.expand,
          children: [
            // Carrousel photos
            PageView.builder(
              controller: _photoController,
              itemCount: _photos.length,
              onPageChanged: (i) => setState(() => _currentPhoto = i),
              itemBuilder: (_, i) => _PhotoSlide(url: _photos[i]),
            ),
            // Gradient overlay bas → transparence
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 90,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black54],
                  ),
                ),
              ),
            ),
            // Indicateur de page bas-centre
            Positioned(
              bottom: 14,
              left: 0,
              right: 0,
              child: _PhotoDots(
                count: _photos.length,
                current: _currentPhoto,
              ),
            ),
            // Badge compteur photos
            Positioned(
              bottom: 14,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.photo_library_outlined,
                        color: Colors.white, size: 12),
                    const SizedBox(width: 4),
                    Text(
                      '${_currentPhoto + 1}/${_photos.length}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Corps principal ────────────────────────────────────────────
  Widget _buildBody(AdModel ad) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Carte principale titre + prix ──
        _buildTitleCard(ad),
        const SizedBox(height: 8),
        // ── Attributs ──
        _buildAttributesCard(ad),
        const SizedBox(height: 8),
        // ── Description ──
        _buildDescriptionCard(ad),
        const SizedBox(height: 8),
        // ── Vendeur ──
        _buildSellerCard(ad),
        const SizedBox(height: 8),
        // ── Sécurité ──
        _buildSafetyCard(),
        const SizedBox(height: 16),
        // ── Annonces similaires ──
        if (_similar.isNotEmpty) _buildSimilarSection(),
        const SizedBox(height: 100),
      ],
    );
  }

  // ─── Titre + Prix + badges ─────────────────────────────────────
  Widget _buildTitleCard(AdModel ad) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Badges ligne
          if (ad.isUrgent || ad.isTopAd || ad.isAvailableOnline)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (ad.isTopAd)
                    _Badge(
                      label: 'TOP ANNONCE',
                      icon: Icons.star_rounded,
                      color: AppColors.badgeTopAd,
                    ),
                  if (ad.isUrgent)
                    _Badge(
                      label: 'URGENT',
                      icon: Icons.bolt_rounded,
                      color: AppColors.badgeUrgent,
                    ),
                  if (ad.isAvailableOnline)
                    _Badge(
                      label: 'DISPONIBLE',
                      icon: Icons.language_rounded,
                      color: AppColors.badgeOnline,
                    ),
                ],
              ),
            ),
          Text(
            ad.title,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
              height: 1.3,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 10),
          // Prix
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                ad.priceDisplay,
                style: TextStyle(
                  fontSize: ad.isFree || ad.isNegotiable ? 18 : 24,
                  fontWeight: FontWeight.w900,
                  color: ad.isFree
                      ? AppColors.badgeOnline
                      : ad.isNegotiable
                          ? AppColors.textSecondary
                          : AppColors.primaryGreen,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Localisation + temps
          Row(
            children: [
              const Icon(Icons.location_on_outlined,
                  size: 15, color: AppColors.textLight),
              const SizedBox(width: 3),
              Text(
                ad.location,
                style: const TextStyle(
                    fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.access_time_outlined,
                  size: 14, color: AppColors.textLight),
              const SizedBox(width: 3),
              Text(
                ad.timeAgo,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textLight),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Attributs ─────────────────────────────────────────────────
  Widget _buildAttributesCard(AdModel ad) {
    final attrs = <Map<String, dynamic>>[
      {
        'icon': Icons.category_outlined,
        'label': 'Catégorie',
        'value': ad.category,
      },
      {
        'icon': Icons.location_city_outlined,
        'label': 'Localisation',
        'value': ad.location,
      },
      // Attributs specifiques selon la categorie
      if (ad.category == 'Véhicules') ...[
        {
          'icon': Icons.sell_outlined,
          'label': 'État',
          'value': ad.conditionLabel.isNotEmpty
              ? ad.conditionLabel
              : 'Occasion',
        },
      ] else if (ad.category == 'Emploi') ...[
        {
          'icon': Icons.business_center_outlined,
          'label': 'Type',
          'value':
              ad.jobTypeLabel.isNotEmpty ? ad.jobTypeLabel : 'Présentiel',
        },
        {
          'icon': Icons.group_outlined,
          'label': 'Nombre de postes',
          'value': '${ad.positionsCount}',
        },
      ] else if (ad.category == 'Électronique' ||
          ad.category == 'Maison & Jardin' ||
          ad.category == 'Bureaux' ||
          ad.category == 'Électroménager') ...[
        {
          'icon': Icons.sell_outlined,
          'label': 'État',
          'value': ad.conditionLabel.isNotEmpty
              ? ad.conditionLabel
              : 'Occasion',
        },
        {
          'icon': Icons.inventory_2_outlined,
          'label': 'Quantité',
          'value': '${ad.quantity}',
        },
      ] else if (ad.category != 'Immobilier') ...[
        {
          'icon': Icons.sell_outlined,
          'label': 'État',
          'value': ad.conditionLabel.isNotEmpty
              ? ad.conditionLabel
              : (ad.isNegotiable
                  ? 'Négociable'
                  : ad.isFree
                      ? 'Gratuit'
                      : 'Prix fixe'),
        },
        {
          'icon': Icons.inventory_2_outlined,
          'label': 'Quantité',
          'value': '${ad.quantity}',
        },
      ],
    ];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Détails de l\'annonce',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          ...attrs.asMap().entries.map((e) {
            final isLast = e.key == attrs.length - 1;
            final attr = e.value;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: _catColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(attr['icon'] as IconData,
                            size: 17, color: _catColor),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            attr['label'] as String,
                            style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textLight,
                                fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            attr['value'] as String,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                      const Spacer(),
                      // chip catégorie
                      if (attr['label'] == 'Catégorie')
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _catColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_catIcon, size: 12, color: _catColor),
                              const SizedBox(width: 4),
                              Text(
                                ad.category,
                                style: TextStyle(
                                    fontSize: 11,
                                    color: _catColor,
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (!isLast)
                  Divider(
                    height: 1,
                    color: AppColors.divider,
                    indent: 46,
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }

  // ─── Description ───────────────────────────────────────────────
  Widget _buildDescriptionCard(AdModel ad) {
    // Description générique réaliste selon la catégorie
    final desc = _generateDescription(ad);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Description',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            desc,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
              height: 1.65,
            ),
          ),
          const SizedBox(height: 12),
          // Tags
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _buildTags(ad),
          ),
        ],
      ),
    );
  }

  String _generateDescription(AdModel ad) {
    // Priorité à la description Firestore
    if (ad.description.isNotEmpty) return ad.description;
    final descs = <String, String>{
      'Véhicules':
          'Véhicule en excellent état de marche. Carrosserie sans accroc majeur, '
          'intérieur propre et bien entretenu. Vidange et filtres récemment changés. '
          'Tous les documents en ordre (carte grise, assurance). Visites bienvenues '
          'sur rendez-vous à Kinshasa. Prix légèrement négociable pour acheteur sérieux.',
      'Électronique':
          'Appareil en parfait état de fonctionnement. Aucune rayure visible, '
          'toutes les fonctionnalités opérationnelles. Vendu avec accessoires d\'origine '
          'et emballage d\'origine. Facture disponible sur demande. Test possible '
          'avant achat. Pas d\'échanges, vente ferme uniquement.',
      'Immobilier':
          'Bien situé dans un quartier calme et sécurisé. Bonne exposition lumineuse, '
          'ventilation naturelle. Réseau eau et électricité (SNEL) disponibles. '
          'Titre foncier en règle, mutation rapide possible. '
          'Visite sur rendez-vous uniquement. Pas de commission pour l\'acheteur.',
      'Maison & Jardin':
          'Article en très bon état, utilisé avec soin. Aucun défaut notable. '
          'Idéal pour une résidence ou un bureau. Disponible immédiatement. '
          'Livraison possible dans Kinshasa selon quantité. '
          'N\'hésitez pas à poser vos questions via WhatsApp.',
      'Mode':
          'Vêtement / accessoire en excellent état, peu ou pas porté. '
          'Tissu de qualité, coutures solides. Taille conforme aux standards '
          'européens. Lavé et repassé, prêt à porter. '
          'Pas d\'échanges ni de retours. Paiement à la remise.',
      'Animaux':
          'Animal en bonne santé, suivi vétérinaire régulier. '
          'Carnet de vaccination à jour (rage, CHPPL). Vermifugé récemment. '
          'Habitué à la vie en famille, sociable avec enfants. '
          'Cession responsable uniquement — pas de zoo ni d\'élevage intensif.',
      'Emploi':
          'Poste à pourvoir immédiatement. Contrat à durée indéterminée (CDI). '
          'Profil recherché : expérience minimum 3 ans dans le domaine. '
          'Avantages : salaire compétitif, transport, assurance maladie. '
          'Envoyer CV + lettre de motivation à l\'adresse indiquée. '
          'Seuls les profils retenus seront contactés.',
      'Services':
          'Service disponible 7j/7 dans tout Kinshasa. '
          'Devis gratuit et sans engagement. Travail soigné et ponctuel, '
          'références disponibles sur demande. '
          'Paiement après prestation. Contactez-nous pour un rendez-vous rapide.',
    };
    return descs[ad.category] ??
        'Article disponible à la vente. Contactez le vendeur pour plus d\'informations. '
            'Visite et test possible avant achat. Prix indiqué ferme sauf négociation convenue.';
  }

  List<Widget> _buildTags(AdModel ad) {
    final tags = <String>[];
    if (ad.isUrgent) tags.add('Vente urgente');
    if (!ad.isFree && !ad.isNegotiable) tags.add('Prix fixe');
    if (ad.isNegotiable) tags.add('Négociable');
    if (ad.isAvailableOnline) tags.add('Transaction en ligne');
    tags.add(ad.category);
    tags.add('RD Congo');

    return tags
        .map((t) => Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.divider),
              ),
              child: Text(
                t,
                style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500),
              ),
            ))
        .toList();
  }

  // ─── Vendeur ────────────────────────────────────────────────────
  Widget _buildSellerCard(AdModel ad) {
    final initials = ad.sellerName.isNotEmpty
        ? ad.sellerName.trim().split(' ').map((w) => w[0]).take(2).join()
        : 'VD';

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _sellerWord,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          // Profil ligne
          Row(
            children: [
              // Avatar
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_catColor, _catColor.withValues(alpha: 0.6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    initials.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            ad.sellerName.isNotEmpty
                                ? ad.sellerName
                                : (_isJobAd
                                    ? 'Recruteur'
                                    : 'Vendeur particulier'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_sellerCertified) ...[
                          const SizedBox(width: 5),
                          const Icon(Icons.verified_rounded,
                              size: 16, color: Color(0xFF1976D2)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(Icons.person_outline_rounded,
                            size: 12, color: AppColors.textLight),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _sellerMemberSince.isNotEmpty
                                ? 'Membre depuis $_sellerMemberSince'
                                : (_isJobAd
                                    ? 'Recruteur sur Tic-Tac'
                                    : 'Membre Tic-Tac'),
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textLight),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Bouton voir profil (pleine largeur, jamais tronqué)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openSellerProfile,
              icon: const Icon(Icons.account_circle_outlined, size: 18),
              label: Text(_isJobAd
                  ? 'Voir le profil du recruteur'
                  : 'Voir le profil du vendeur'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryGreen,
                side: const BorderSide(color: AppColors.primaryGreen),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 10),
                textStyle: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Stats vendeur
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  _SellerStat(
                      value: '$_sellerAdsCount',
                      label: _sellerAdsCount > 1 ? 'Annonces' : 'Annonce'),
                  const VerticalDivider(
                      width: 1, color: AppColors.divider, indent: 4, endIndent: 4),
                  _SellerStat(
                      value: _sellerCertified ? 'Certifié' : 'Standard',
                      label: 'Statut'),
                  const VerticalDivider(
                      width: 1, color: AppColors.divider, indent: 4, endIndent: 4),
                  _SellerStat(
                      value: ad.location.split(',').first.trim(),
                      label: 'Localisation'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Boutons contact principaux
          Row(
            children: [
              Expanded(
                child: _ContactBtn(
                  icon: Icons.phone_outlined,
                  label: 'Appeler',
                  color: AppColors.primaryGreen,
                  onTap: _callSeller,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ContactBtn(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Message',
                  color: AppColors.accentOrange,
                  onTap: _messageSeller,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // WhatsApp
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _whatsappSeller,
              icon: const Icon(Icons.message_outlined, size: 18),
              label: const Text('Contacter via WhatsApp'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF25D366),
                side: const BorderSide(color: Color(0xFF25D366)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                textStyle: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Sécurité ───────────────────────────────────────────────────
  Widget _buildSafetyCard() {
    final tips = [
      _SafetyTip(
        icon: Icons.handshake_outlined,
        text: _isJobAd
            ? 'Rencontrez le recruteur dans un lieu public animé'
            : 'Rencontrez le vendeur dans un lieu public animé',
      ),
      _SafetyTip(
        icon: Icons.visibility_outlined,
        text: 'Inspectez l\'article avant tout paiement',
      ),
      _SafetyTip(
        icon: Icons.money_off_outlined,
        text: 'N\'envoyez jamais d\'argent à l\'avance',
      ),
      _SafetyTip(
        icon: Icons.group_outlined,
        text: 'Si possible, venez accompagné d\'un proche',
      ),
    ];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.security_outlined,
                    color: AppColors.primaryGreen, size: 20),
              ),
              const SizedBox(width: 10),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Conseils de sécurité',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    'Pour votre protection',
                    style: TextStyle(
                        fontSize: 11.5, color: AppColors.textLight),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...tips.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(t.icon,
                          size: 16, color: AppColors.primaryGreen),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          t.text,
                          style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                              height: 1.4),
                        ),
                      ),
                    ),
                  ],
                ),
              )),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => showSafetyTips(context),
            child: const Row(
              children: [
                Text(
                  'En savoir plus sur la sécurité',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(width: 2),
                Icon(Icons.arrow_forward_ios_rounded,
                    size: 12, color: AppColors.primaryGreen),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Annonces similaires ────────────────────────────────────────
  Widget _buildSimilarSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Annonces similaires',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Text(
                    'Dans la catégorie ${widget.ad.category}',
                    style: const TextStyle(
                        fontSize: 11.5, color: AppColors.textLight),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: const Text(
                  'Voir tout',
                  style: TextStyle(
                      fontSize: 13,
                      color: AppColors.primaryGreen,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 230,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _similar.length,
            itemBuilder: (_, i) {
              final sim = _similar[i];
              return GestureDetector(
                onTap: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                      builder: (_) => DetailScreen(ad: sim)),
                ),
                child: Container(
                  width: 158,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Image
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(12)),
                        child: AdImage(
                          sim.imageUrl,
                          height: 110,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sim.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              sim.priceDisplay,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryGreen,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(Icons.location_on_outlined,
                                    size: 10, color: AppColors.textLight),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    sim.location.split(',').first,
                                    style: const TextStyle(
                                        fontSize: 10.5,
                                        color: AppColors.textLight),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ─── Bottom CTAs ────────────────────────────────────────────────
  Widget _buildBottomCTAs(AdModel ad) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Row(
        children: [
          // Favori + Partager
          _BottomAction(
            icon: _isFav
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            iconColor: _isFav ? Colors.red : AppColors.textSecondary,
            label: 'Favoris',
            onTap: _toggleFavorite,
          ),
          const SizedBox(width: 8),
          _BottomAction(
            icon: Icons.share_outlined,
            label: 'Partager',
            onTap: _share,
          ),
          const SizedBox(width: 12),
          // Bouton Contacter principal
          Expanded(
            flex: 3,
            child: ElevatedButton.icon(
              onPressed: _whatsappSeller,
              icon: const Icon(Icons.chat_rounded, size: 18),
              label: Text(_isJobAd
                  ? 'Contacter le recruteur'
                  : 'Contacter le vendeur'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                textStyle: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Actions ──────────────────────────────────────────────────

  /// Numéro du vendeur nettoyé (chiffres uniquement, format international).
  String get _sellerDigits {
    var p = widget.ad.sellerPhone.replaceAll(RegExp(r'[^\d+]'), '');
    if (p.startsWith('+')) p = p.substring(1);
    if (p.startsWith('0')) p = '243${p.substring(1)}';
    if (!p.startsWith('243') && p.isNotEmpty) p = '243$p';
    return p;
  }

  void _noPhone() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content:
            Text('Numéro du vendeur indisponible pour cette annonce.'),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _callSeller() async {
    final digits = _sellerDigits;
    if (digits.isEmpty) return _noPhone();
    final uri = Uri.parse('tel:+$digits');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      _whatsappSeller(); // fallback web : WhatsApp
    }
  }

  Future<void> _messageSeller() async {
    // Message = WhatsApp direct (numéro du profil vendeur)
    _whatsappSeller();
  }

  Future<void> _whatsappSeller() async {
    final digits = _sellerDigits;
    if (digits.isEmpty) return _noPhone();
    final text = Uri.encodeComponent(
        'Bonjour ! Je suis intéressé(e) par votre annonce "${widget.ad.title}" (${widget.ad.priceDisplay}) vue sur Tic-Tac.');
    final uri = Uri.parse('https://wa.me/$digits?text=$text');
    try {
      final ok =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) _noPhone();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d\'ouvrir WhatsApp.'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Partage l'annonce via WhatsApp (canal n°1 en RDC).
  /// Référence courte et lisible de l'annonce (ex. TT-4F9A2C).
  /// Doit rester identique à `shortRef` des Cloud Functions.
  static String adRef(String id) {
    final clean = id.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final tail = clean.length > 6 ? clean.substring(clean.length - 6) : clean;
    return 'TT-${tail.toUpperCase()}';
  }

  /// Lien public de l'annonce : cette page porte les balises Open Graph
  /// qui permettent à WhatsApp d'afficher photo, titre et description.
  static String adLink(String id) =>
      'https://europe-west1-tic-tac-efc69.cloudfunctions.net/adPreview/$id';

  Future<void> _share() async {
    final ad = widget.ad;
    final ref = adRef(ad.id);
    final link = adLink(ad.id);

    // Résumé court de la description, pour un message lisible.
    final resume = ad.description.replaceAll(RegExp(r'\s+'), ' ').trim();
    final extrait =
        resume.length > 140 ? '${resume.substring(0, 140)}…' : resume;

    final message = StringBuffer()
      ..writeln('Bonjour,')
      ..writeln("J'ai trouvé cette annonce qui pourrait t'intéresser.")
      ..writeln()
      ..writeln('*${ad.title}*')
      ..writeln('${ad.priceDisplay} · ${ad.location}')
      ..writeln('Réf. $ref');
    if (extrait.isNotEmpty) {
      message
        ..writeln()
        ..writeln(extrait);
    }
    message
      ..writeln()
      ..writeln(link)
      ..write('Vu sur Tic-Tac — Achetez & Vendez partout en RDC.');

    final text = Uri.encodeComponent(message.toString());
    try {
      await launchUrl(Uri.parse('https://wa.me/?text=$text'),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'ouvrir le partage.')),
        );
      }
    }
  }

  /// Signale l'annonce à l'équipe Tic-Tac (WhatsApp de contact
  /// configuré par l'admin), avec la référence de l'annonce.
  Future<void> _reportAd() async {
    final settings = await SettingsService.instance.fetch();
    final digits =
        settings.contactWhatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    if (!mounted) return;
    if (digits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Le signalement est momentanément indisponible.'),
      ));
      return;
    }
    final ad = widget.ad;
    final text = Uri.encodeComponent(
        'Bonjour Tic-Tac, je souhaite signaler l\'annonce « ${ad.title} » '
        '(réf. ${ad.id}, vendeur : ${ad.sellerName}). Motif : ');
    try {
      await launchUrl(Uri.parse('https://wa.me/$digits?text=$text'),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'ouvrir WhatsApp.')),
        );
      }
    }
  }

  void _showReportSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Options',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              ...[
                _SheetOption(
                  icon: Icons.flag_outlined,
                  label: 'Signaler cette annonce',
                  onTap: () {
                    Navigator.pop(context);
                    _reportAd();
                  },
                ),
                _SheetOption(
                  icon: Icons.share_outlined,
                  label: 'Partager sur WhatsApp',
                  onTap: () {
                    Navigator.pop(context);
                    _share();
                  },
                ),
                _SheetOption(
                  icon: Icons.security_outlined,
                  label: 'Conseils de sécurité',
                  onTap: () {
                    Navigator.pop(context);
                    showSafetyTips(context);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  SOUS-WIDGETS PRIVÉS
// ════════════════════════════════════════════════════════════════════════════════

class _PhotoSlide extends StatelessWidget {
  final String url;
  const _PhotoSlide({required this.url});

  @override
  Widget build(BuildContext context) => AdImage(
        url,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
}

class _PhotoDots extends StatelessWidget {
  final int count;
  final int current;
  const _PhotoDots({required this.count, required this.current});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(
          count,
          (i) => AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: current == i ? 20 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: current == i
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      );
}

class _CircleAction extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final VoidCallback onTap;
  const _CircleAction(
      {required this.icon, this.iconColor, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor ?? Colors.white, size: 18),
        ),
      );
}

class _Badge extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  const _Badge(
      {required this.label, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4),
            ),
          ],
        ),
      );
}

class _ContactBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ContactBtn(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) => ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(vertical: 12),
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      );
}

class _SellerStat extends StatelessWidget {
  final String value;
  final String label;
  const _SellerStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                  fontSize: 10.5, color: AppColors.textLight),
            ),
          ],
        ),
      );
}

class _BottomAction extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final VoidCallback onTap;
  const _BottomAction(
      {required this.icon,
      this.iconColor,
      required this.label,
      required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.divider),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  color: iconColor ?? AppColors.textSecondary,
                  size: 20),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                    fontSize: 9.5, color: AppColors.textLight),
              ),
            ],
          ),
        ),
      );
}

class _SafetyTip {
  final IconData icon;
  final String text;
  const _SafetyTip({required this.icon, required this.text});
}

class _SheetOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SheetOption(
      {required this.icon,
      required this.label,
      required this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: AppColors.textSecondary),
        ),
        title:
            Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        trailing: const Icon(Icons.chevron_right,
            size: 18, color: AppColors.textLight),
        onTap: onTap,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 0, vertical: 2),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10)),
      );
}
