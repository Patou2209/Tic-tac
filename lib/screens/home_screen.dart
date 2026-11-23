import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../services/auth_service.dart';
import '../services/notifications_service.dart';
import 'admin_notifications_screen.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/ad_card.dart';
import '../widgets/category_grid.dart';
import 'listing_screen.dart';
import 'detail_screen.dart';
import 'account_screen.dart';
import 'signup_screen.dart';
import 'post_ad_screen.dart';
import 'search_screen.dart';
import 'favorites_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/settings_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentBannerIndex = 0;
  int _bottomNavIndex = 0;
  final PageController _pageController = PageController();
  final ScrollController _scrollController = ScrollController();
  bool _showCompactSearch = false;

  final List<_BannerData> _banners = const [
    _BannerData(
      title: 'Achetez & Vendez\npartout en RDC',
      subtitle: 'Votre marketplace 100% congolaise',
      accent: Color(0xFFFF5733),
      icon: Icons.storefront_outlined,
      bgFrom: Color(0xFF0E6B2D),
      bgTo: Color(0xFF085B24),
    ),
    _BannerData(
      title: 'Bonnes affaires\nprès de chez vous',
      subtitle: 'Kinshasa · Lubumbashi · Goma · +',
      accent: Color(0xFFFFB300),
      icon: Icons.local_offer_outlined,
      bgFrom: Color(0xFF1565C0),
      bgTo: Color(0xFF0D47A1),
    ),
  ];

  // ── Données Firestore ──
  List<AdModel> _featuredAds = [];
  List<AdModel> _recentAds = [];
  int _statAds = 0;
  int _statSellers = 0;
  bool _isLoadingAds = true;
  String? _adsError;

  StreamSubscription<User?>? _authSub;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      final show = _scrollController.offset > 170;
      if (show != _showCompactSearch) {
        setState(() => _showCompactSearch = show);
      }
    });
    // Réagir à la connexion / déconnexion (cloche admin, restrictions)
    NotificationsService.instance.addListener(_onNotifChanged);
    _authSub = AuthService.instance.authState.listen((user) async {
      if (user != null) {
        await AuthService.instance.isAdmin(); // démarre la cloche si admin
      }
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAds());
  }

  void _onNotifChanged() {
    if (mounted) setState(() {});
  }

  /// Ouvre l'écran de recherche avec la requête saisie
  void _openSearch(String query, String city) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SearchScreen(initialQuery: query, initialCity: city),
      ),
    );
  }

  Future<void> _loadAds() async {
    try {
      setState(() {
        _isLoadingAds = true;
        _adsError = null;
      });
      final featured = await AdsService.instance.fetchFeatured();
      final recent = await AdsService.instance.fetchRecent();
      // Statistiques réelles calculées depuis Firestore
      final all = await AdsService.instance.fetchAll();
      final online = all.where((a) => a.isOnline).toList();
      final sellers = online
          .map((a) => a.userId.isNotEmpty ? a.userId : a.sellerName)
          .where((s) => s.isNotEmpty)
          .toSet();
      if (!mounted) return;
      setState(() {
        _featuredAds = featured;
        _recentAds = recent;
        _statAds = online.length;
        _statSellers = sellers.length;
        _isLoadingAds = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // Repli : données locales d'exemple si Firestore inaccessible
        _featuredAds = sampleFeaturedAds;
        _recentAds = sampleRecentAds;
        _isLoadingAds = false;
        _adsError = 'Connexion Firestore impossible — données locales affichées';
      });
    }
  }

  @override
  void dispose() {
    NotificationsService.instance.removeListener(_onNotifChanged);
    _authSub?.cancel();
    _scrollController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════════
  //  ROOT
  // ═══════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: NestedScrollView(
          controller: _scrollController,
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              pinned: true,
              floating: true,
              snap: true,
              expandedHeight: 0,
              collapsedHeight: 64,
              toolbarHeight: 64,
              backgroundColor: AppColors.primaryGreen,
              surfaceTintColor: Colors.transparent,
              shadowColor: Colors.black.withValues(alpha: 0.2),
              elevation: innerBoxIsScrolled ? 4 : 0,
              title: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: _AppBarTitle(
                    showSearch: _showCompactSearch, onSearch: _openSearch),
              ),
              titleSpacing: 14,
              actions: [
                _buildBellButton(),
                IconButton(
                  tooltip: 'Mon compte',
                  icon: const Icon(Icons.person_outline,
                      color: Colors.white, size: 26),
                  onPressed: () {
                    if (AuthService.instance.isLoggedIn) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const AccountScreen()),
                      );
                    } else {
                      _showLoginSheet(context);
                    }
                  },
                ),
                const SizedBox(width: 4),
              ],
            ),
          ],
          body: RefreshIndicator(
            onRefresh: () async {
              await AdsService.instance.fetchAll(forceRefresh: true);
              await _loadAds();
            },
            color: AppColors.primaryGreen,
            child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHero(),
                _buildStatsBar(),
                _buildPromoStrip(),
                _buildCategoriesSection(),
                _buildTopAdsSection(),
                _buildRecentHeader(),
                _buildRecentGrid(),
                _buildSafetyCard(),
                _buildDownloadBanner(),
                const SizedBox(height: 88),
              ],
            ),
          ),
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
      floatingActionButton:
          AuthService.instance.isAdminSync ? null : _buildFAB(),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  HERO
  // ═══════════════════════════════════════════════════════════════
  Widget _buildHero() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryGreen, Color(0xFF074A1C)],
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 168,
            child: PageView.builder(
              controller: _pageController,
              itemCount: _banners.length,
              onPageChanged: (i) => setState(() => _currentBannerIndex = i),
              itemBuilder: (_, i) => _BannerSlide(data: _banners[i]),
            ),
          ),
          // dot indicators
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _banners.length,
                (i) => GestureDetector(
                  onTap: () => _pageController.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeInOut,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: _currentBannerIndex == i ? 22 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _currentBannerIndex == i
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
            child: TicTacSearchBar(onSearch: _openSearch),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  STATS BAR
  // ═══════════════════════════════════════════════════════════════
  String _formatStat(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)} M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)} K';
    return '$n';
  }

  /// Seuil minimal avant d'afficher les statistiques publiquement :
  /// des compteurs à zéro nuisent à la première impression.
  static const int _kStatsDisplayThreshold = 10;

  Widget _buildStatsBar() {
    // Masquer la barre tant que la plateforme n'a pas assez d'annonces.
    if (!_isLoadingAds && _statAds < _kStatsDisplayThreshold) {
      return const SizedBox.shrink();
    }
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            _StatCell(value: _formatStat(_statAds), label: 'Annonces'),
            const _VDivider(),
            _StatCell(value: _formatStat(_statSellers), label: 'Vendeurs'),
            const _VDivider(),
            _StatCell(
                value: '${sampleCategories.length}', label: 'Catégories'),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  PROMO STRIP  (horizontal chips — rapides & humains)
  // ═══════════════════════════════════════════════════════════════
  Widget _buildPromoStrip() {
    final promos = [
      _PromoChip(Icons.bolt_outlined, 'Annonces Urgentes', AppColors.badgeUrgent),
      _PromoChip(Icons.star_outline_rounded, 'Top Annonces', AppColors.badgeTopAd),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 10, 0, 0),
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: promos.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final p = promos[i];
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: p.color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: p.color.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(p.icon, size: 15, color: p.color),
                const SizedBox(width: 6),
                Text(
                  p.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.color,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  CATEGORIES
  // ═══════════════════════════════════════════════════════════════
  Widget _buildCategoriesSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Catégories',
                        style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3)),
                    const SizedBox(height: 2),
                    Text('Trouvez exactement ce qu\'il vous faut',
                        style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textLight)),
                  ],
                ),
                TextButton(
                  onPressed: () {},
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    foregroundColor: AppColors.primaryGreen,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Tout voir',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: CategoryGrid(
              categories: sampleCategories,
              onCategoryTap: (cat) => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ListingScreen(category: cat),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  TOP ADS
  // ═══════════════════════════════════════════════════════════════
  Widget _buildTopAdsSection() {
    // Section repliée complètement quand il n'y a rien à montrer :
    // un espace vide sans contenu dégrade la densité de l'écran.
    if (!_isLoadingAds && _featuredAds.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.badgeTopAd,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('TOP',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                        letterSpacing: 1.2)),
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Annonces en vedette',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.2)),
                    Text('Sélectionnées par nos équipes',
                        style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textLight)),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 248,
          child: _isLoadingAds
              ? const Center(
                  child: CircularProgressIndicator(
                      color: AppColors.primaryGreen, strokeWidth: 2.5))
              : ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _featuredAds.length,
                  itemBuilder: (_, i) => SizedBox(
                    width: 186,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: AdCard(
                        ad: _featuredAds[i],
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DetailScreen(ad: _featuredAds[i]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  RECENT ADS
  // ═══════════════════════════════════════════════════════════════
  Widget _buildRecentHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Annonces récentes',
                      style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.3)),
                  SizedBox(height: 2),
                  Text('À Kinshasa et partout en RDC',
                      style: TextStyle(fontSize: 12, color: AppColors.textLight)),
                ],
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            const ListingScreen(openFilters: true)),
                  );
                },
                icon: const Icon(Icons.tune_rounded, size: 15),
                label: const Text('Filtres',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryGreen,
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const CategoryChips(),
        ],
      ),
    );
  }

  Widget _buildRecentGrid() {
    if (_isLoadingAds) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: CircularProgressIndicator(
              color: AppColors.primaryGreen, strokeWidth: 2.5),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          if (_adsError != null)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.wifi_off_rounded,
                      size: 15, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_adsError!,
                        style: const TextStyle(
                            fontSize: 11.5, color: Colors.orange)),
                  ),
                  GestureDetector(
                    onTap: _loadAds,
                    child: const Text('Réessayer',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryGreen)),
                  ),
                ],
              ),
            ),
          if (_recentAds.isEmpty)
            _buildEmptyAdsState()
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.70,
                crossAxisSpacing: 9,
                mainAxisSpacing: 9,
              ),
              itemCount: _recentAds.length,
              itemBuilder: (_, i) => AdCard(
                ad: _recentAds[i],
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DetailScreen(ad: _recentAds[i]),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// État vide chaleureux : invite à l'action plutôt que de constater
  /// l'absence de contenu. L'admin ne voit pas le CTA de publication.
  Widget _buildEmptyAdsState() {
    final isAdmin = AuthService.instance.isAdminSync;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: AppColors.primaryGreen.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: AppColors.primaryGreen.withValues(alpha: 0.12)),
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.primaryGreen.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.storefront_outlined,
                size: 36, color: AppColors.primaryGreen),
          ),
          const SizedBox(height: 16),
          const Text('La place du marché vous attend !',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary)),
          const SizedBox(height: 6),
          Text(
            isAdmin
                ? 'Aucune annonce en ligne pour le moment. '
                    'Les nouvelles publications apparaîtront ici.'
                : 'Soyez le premier à publier dans votre quartier '
                    'et touchez des milliers d\'acheteurs en RDC.',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
                height: 1.5),
          ),
          if (!isAdmin) ...[
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () => _openPostAd(context),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Publier ma première annonce',
                  style: TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  SAFETY CARD
  // ═══════════════════════════════════════════════════════════════
  Widget _buildSafetyCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 28, 14, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryGreen.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
            color: AppColors.primaryGreen.withValues(alpha: 0.15)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.primaryGreen.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.security_outlined,
                  color: AppColors.primaryGreen, size: 26),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Transactez en sécurité',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryGreen,
                          letterSpacing: -0.2)),
                  SizedBox(height: 4),
                  Text(
                    'Rencontrez l\'acheteur dans un lieu public. N\'envoyez jamais d\'argent avant réception.',
                    style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right,
                color: AppColors.primaryGreen, size: 22),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  DOWNLOAD APP BANNER
  // ═══════════════════════════════════════════════════════════════
  Widget _buildDownloadBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 16, 14, 0),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A237E), Color(0xFF283593)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Faites connaître Tic-Tac',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
                const SizedBox(height: 4),
                Text('Recommandez l\'app à vos proches',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 12)),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: _shareApp,
                  child: const _StoreButton(
                      icon: Icons.share_rounded,
                      label: 'Partager l\'application'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.smartphone,
                color: Colors.white, size: 32),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  BOTTOM NAV
  // ═══════════════════════════════════════════════════════════════
  Widget _buildBottomNav() {
    final isAdmin = AuthService.instance.isAdminSync;
    return BottomAppBar(
      color: Colors.white,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      notchMargin: 8,
      shape: const CircularNotchedRectangle(),
      child: SizedBox(
        height: 58,
        child: Row(
          children: [
            _NavItem(0, Icons.home_outlined, Icons.home_rounded, 'Accueil',
                _bottomNavIndex, (i) {
              setState(() => _bottomNavIndex = i);
            }),
            _NavItem(1, Icons.search_outlined, Icons.search, 'Recherche',
                _bottomNavIndex, (i) {
              setState(() => _bottomNavIndex = i);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SearchScreen()),
              ).then((_) {
                if (mounted) setState(() => _bottomNavIndex = 0);
              });
            }),
            if (!isAdmin) const SizedBox(width: 58),
            if (!isAdmin)
              _NavItem(2, Icons.favorite_border_rounded,
                  Icons.favorite_rounded, 'Favoris', _bottomNavIndex, (i) {
                setState(() => _bottomNavIndex = i);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const FavoritesScreen()),
                ).then((_) {
                  if (mounted) setState(() => _bottomNavIndex = 0);
                });
              }),
            _NavItem(3, Icons.support_agent_outlined,
                Icons.support_agent_rounded, 'Contact', _bottomNavIndex,
                (i) {
              _openContact(context);
            }),
          ],
        ),
      ),
    );
  }

  /// Ouvre la fiche Contact : adresse + redirection WhatsApp.
  /// Les coordonnées sont configurables dans les paramètres Admin.
  Future<void> _openContact(BuildContext context) async {
    final settings = await SettingsService.instance.fetch();
    if (!context.mounted) return;
    final whatsapp = settings.contactWhatsapp.trim();
    final address = settings.contactAddress.trim();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text('Contactez-nous',
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text(
                  'Une question ? Notre équipe Tic-Tac est à votre écoute.',
                  style: TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              if (address.isNotEmpty) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on_outlined,
                        size: 20, color: AppColors.primaryGreen),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(address,
                          style: const TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textPrimary,
                              height: 1.4)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (whatsapp.isNotEmpty)
                Row(
                  children: [
                    const Icon(Icons.phone_outlined,
                        size: 20, color: AppColors.primaryGreen),
                    const SizedBox(width: 10),
                    Text(whatsapp,
                        style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary)),
                  ],
                ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: whatsapp.isEmpty
                      ? null
                      : () => _launchContactWhatsapp(whatsapp),
                  icon: const Icon(Icons.chat_rounded, size: 20),
                  label: const Text('Nous écrire sur WhatsApp',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              if (whatsapp.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                      'Numéro WhatsApp non configuré pour le moment.',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Partage l'application via WhatsApp (canal n°1 en RDC).
  Future<void> _shareApp() async {
    final text = Uri.encodeComponent(
        'Découvre Tic-Tac, la marketplace 100% congolaise pour acheter '
        'et vendre partout en RDC ! 🇨🇩');
    final uri = Uri.parse('https://wa.me/?text=$text');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'ouvrir le partage.')),
        );
      }
    }
  }

  Future<void> _launchContactWhatsapp(String number) async {
    final digits = number.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    final text = Uri.encodeComponent(
        'Bonjour Tic-Tac ! Je vous contacte depuis l\'application.');
    final uri = Uri.parse('https://wa.me/$digits?text=$text');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d\'ouvrir WhatsApp.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Cloche de notifications. Pour un admin : badge avec le nombre de
  /// paiements à valider non lus + ouverture de la page Notifications.
  Widget _buildBellButton() {
    final isAdmin = AuthService.instance.isAdminSync;
    final unread = isAdmin ? NotificationsService.instance.unreadCount : 0;
    return IconButton(
      tooltip: 'Notifications',
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_outlined,
              color: Colors.white, size: 26),
          if (unread > 0)
            Positioned(
              top: -5,
              right: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 4.5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                      color: AppColors.primaryGreen, width: 1.2),
                ),
                constraints:
                    const BoxConstraints(minWidth: 16, minHeight: 15),
                child: Text(
                  unread > 99 ? '99+' : '$unread',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 9.5,
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      height: 1.2),
                ),
              ),
            ),
        ],
      ),
      onPressed: () {
        if (isAdmin) {
          Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const AdminNotificationsScreen()),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Aucune nouvelle notification.')),
          );
        }
      },
    );
  }

  Widget _buildFAB() {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.accentOrange.withValues(alpha: 0.45),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: FloatingActionButton(
        onPressed: () => _openPostAd(context),
        backgroundColor: AppColors.accentOrange,
        elevation: 0,
        shape: const CircleBorder(),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, color: Colors.white, size: 24),
            Text('Publier',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3)),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  SHEETS
  // ═══════════════════════════════════════════════════════════════
  void _showLoginSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _LoginSheet(),
    );
  }

  Future<void> _openPostAd(BuildContext context) async {
    if (!AuthService.instance.isLoggedIn) {
      // Il faut être connecté pour publier
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connectez-vous pour publier une annonce'),
          backgroundColor: AppColors.accentOrange,
        ),
      );
      _showLoginSheet(context);
      return;
    }
    // Un administrateur ne publie pas d'annonces
    if (await AuthService.instance.isAdmin()) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Un compte administrateur ne peut pas publier d\'annonces.'),
          backgroundColor: AppColors.accentOrange,
        ),
      );
      return;
    }
    if (!context.mounted) return;
    final published = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PostAdScreen()),
    );
    if (published == true) {
      _loadAds(); // Rafraîchir la liste avec la nouvelle annonce
    }
  }
}

// ════════════════════════════════════════════════════════════════════
//  SMALL PRIVATE WIDGETS
// ════════════════════════════════════════════════════════════════════

class _BannerData {
  final String title;
  final String subtitle;
  final Color accent;
  final IconData icon;
  final Color bgFrom;
  final Color bgTo;
  const _BannerData({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.icon,
    required this.bgFrom,
    required this.bgTo,
  });
}

class _AppBarTitle extends StatelessWidget {
  final bool showSearch;
  final void Function(String query, String city)? onSearch;
  const _AppBarTitle({required this.showSearch, this.onSearch});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Logo box
        Container(
          width: 34,
          height: 34,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(9),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.asset(
              'assets/icons/logo.png',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(
                  Icons.storefront_rounded,
                  color: AppColors.primaryGreen,
                  size: 18),
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (!showSearch)
          RichText(
            text: const TextSpan(
              children: [
                TextSpan(
                  text: 'Tic',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5),
                ),
                TextSpan(
                  text: '\u2022',
                  style: TextStyle(
                      color: AppColors.accentOrange,
                      fontSize: 22,
                      fontWeight: FontWeight.w900),
                ),
                TextSpan(
                  text: 'Tac',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5),
                ),
              ],
            ),
          )
        else
          Expanded(child: TicTacSearchBar(isCompact: true, onSearch: onSearch)),
      ],
    );
  }
}

class _BannerSlide extends StatelessWidget {
  final _BannerData data;
  const _BannerSlide({required this.data});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(data.title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        height: 1.22,
                        letterSpacing: -0.4)),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(data.subtitle,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500)),
                ),
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: () {},
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                        color: data.accent.withValues(alpha: 0.9), width: 1.5),
                    backgroundColor: data.accent.withValues(alpha: 0.18),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 9),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Publier une annonce',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: Colors.white)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12), width: 1.5),
            ),
            child: Icon(data.icon,
                color: Colors.white.withValues(alpha: 0.85), size: 38),
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String value;
  final String label;
  const _StatCell({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primaryGreen,
                    letterSpacing: -0.3)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(
                    fontSize: 10.5, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  const _VDivider();
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 26, color: AppColors.divider);
}

class _PromoChip {
  final IconData icon;
  final String label;
  final Color color;
  const _PromoChip(this.icon, this.label, this.color);
}

class _StoreButton extends StatelessWidget {
  final IconData icon;
  final String label;
  const _StoreButton({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 14),
          const SizedBox(width: 5),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final int index;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _NavItem(this.index, this.icon, this.activeIcon, this.label,
      this.currentIndex, this.onTap);

  @override
  Widget build(BuildContext context) {
    final isActive = currentIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => onTap(index),
        highlightColor: Colors.transparent,
        splashColor: AppColors.primaryGreen.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isActive ? activeIcon : icon,
              color: isActive ? AppColors.primaryGreen : AppColors.textLight,
              size: 24,
            ),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: 10,
                    fontWeight:
                        isActive ? FontWeight.w700 : FontWeight.w500,
                    color: isActive
                        ? AppColors.primaryGreen
                        : AppColors.textLight)),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
//  LOGIN SHEET
// ════════════════════════════════════════════════════════════════════
class _LoginSheet extends StatefulWidget {
  const _LoginSheet();

  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<_LoginSheet> {
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Veuillez remplir tous les champs.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await AuthService.instance.signIn(email, pass);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    // Succès : fermer le sheet puis rediriger vers Mon Compte
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AccountScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.only(
          top: 16,
          left: 24,
          right: 24,
          bottom: MediaQuery.of(context).viewInsets.bottom + 28,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              // logo
              Center(
                child: RichText(
                  text: const TextSpan(children: [
                    TextSpan(
                        text: 'Tic',
                        style: TextStyle(
                            color: AppColors.primaryGreen,
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5)),
                    TextSpan(
                        text: '\u2022',
                        style: TextStyle(
                            color: AppColors.accentOrange,
                            fontSize: 30,
                            fontWeight: FontWeight.w900)),
                    TextSpan(
                        text: 'Tac',
                        style: TextStyle(
                            color: AppColors.primaryGreen,
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5)),
                  ]),
                ),
              ),
              const SizedBox(height: 6),
              const Center(
                child: Text('Connectez-vous à votre compte',
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 14)),
              ),
              const SizedBox(height: 26),
              // email
              _FormField(
                label: 'Adresse e-mail',
                hint: 'votre@email.com',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                controller: _emailCtrl,
              ),
              const SizedBox(height: 12),
              // password
              _FormField(
                label: 'Mot de passe',
                hint: '••••••••',
                icon: Icons.lock_outlined,
                obscure: _obscure,
                controller: _passCtrl,
                suffix: IconButton(
                  icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: AppColors.textLight),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {},
                  child: const Text('Mot de passe oublié ?',
                      style: TextStyle(
                          color: AppColors.primaryGreen,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 4),
              // erreur
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          size: 17, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_error!,
                            style: const TextStyle(
                                fontSize: 12.5, color: Colors.red)),
                      ),
                    ],
                  ),
                ),
              // CTA
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: Colors.white))
                      : const Text('Se connecter',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 18),
              const Row(children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Text('ou continuer avec',
                      style: TextStyle(
                          color: AppColors.textLight, fontSize: 12.5)),
                ),
                Expanded(child: Divider()),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: _SocialBtn(
                    icon: Icons.language,
                    label: 'Google',
                    iconColor: const Color(0xFFDB4437),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SocialBtn(
                    icon: Icons.facebook,
                    label: 'Facebook',
                    iconColor: const Color(0xFF1877F2),
                  ),
                ),
              ]),
              const SizedBox(height: 20),
              Center(
                child: Text.rich(
                  TextSpan(
                    text: 'Pas encore de compte ? ',
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 13.5),
                    children: [
                      WidgetSpan(
                        child: GestureDetector(
                          onTap: () {
                            Navigator.pop(context); // fermer la feuille login
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const SignUpScreen()),
                            );
                          },
                          child: const Text("S'inscrire gratuitement",
                              style: TextStyle(
                                  color: AppColors.primaryGreen,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ────── micro widgets ──────────────────────────────────────────────
class _FormField extends StatelessWidget {
  final String label;
  final String hint;
  final IconData icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final Widget? suffix;
  final TextEditingController? controller;

  const _FormField({
    required this.label,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.keyboardType,
    this.suffix,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboardType,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 20, color: AppColors.textLight),
            suffixIcon: suffix,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.divider)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.divider)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                    color: AppColors.primaryGreen, width: 1.8)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
        ),
      ],
    );
  }
}

class _SocialBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  const _SocialBtn(
      {required this.icon, required this.label, required this.iconColor});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () {},
      icon: Icon(icon, color: iconColor, size: 18),
      label: Text(label,
          style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 13)),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.divider),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}
