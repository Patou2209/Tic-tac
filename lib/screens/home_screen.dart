import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../services/auth_service.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/ad_card.dart';
import '../widgets/category_grid.dart';
import 'listing_screen.dart';
import 'detail_screen.dart';
import '../services/notifications_service.dart';
import 'notifications_screen.dart';
import 'account_screen.dart';
import 'phone_login_screen.dart';
import '../widgets/promo_banner.dart';
import '../widgets/safety_tips.dart';
import 'post_ad_screen.dart';
import 'payment_screen.dart';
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
  bool _showAllCategories = false;

  /// Pagination des annonces de l'accueil.
  static const int _kAdsPerPage = 20;
  int _recentPage = 0;
  final GlobalKey _recentHeaderKey = GlobalKey();
  final GlobalKey<PromoBannerState> _promoKey = GlobalKey<PromoBannerState>();

  /// Nombre de catégories par ligne (une seule ligne affichée replié).
  static const int _kCategoriesPerRow = 4;

  /// Le nombre de vendeurs n'est public qu'une fois ce palier atteint.
  static const int _kSellersDisplayThreshold = 100;

  final List<_BannerData> _banners = const [
    _BannerData(
      title: 'Achetez & Vendez\npartout en RDC',
      subtitle: 'Tout un marché, près de chez vous.',
      accent: Color(0xFFFF5733),
      icon: Icons.storefront_outlined,
      bgFrom: Color(0xFF0E6B2D),
      bgTo: Color(0xFF085B24),
    ),
    _BannerData(
      title: 'Bonnes affaires\nprès de chez vous',
      subtitle: 'Kinshasa · Lubumbashi · Goma · Et partout ailleurs',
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
    // Réagir à la connexion / déconnexion (restrictions admin)
    _authSub = AuthService.instance.authState.listen((user) async {
      if (user != null) {
        await AuthService.instance.isAdmin();
      }
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAds();
      _reprendreOperationEnCours();
      // Menage : les annonces jamais reglees au-dela de 24 h sont
      // abandonnees, pour ne pas encombrer la file de l'administrateur.
      unawaited(AdsService.instance.purgeUnpaidAds());
    });
  }

  /// Reprise d'une opération laissée en suspens.
  ///
  /// Le règlement Mobile Money se fait hors de l'application : l'utilisateur
  /// la quitte puis revient. On le ramène alors directement là où il s'était
  /// arrêté, plutôt que de le laisser chercher son annonce.
  Future<void> _reprendreOperationEnCours() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    try {
      final mes = await AdsService.instance.fetchByUser(user.uid);
      final enAttente = mes.where((a) => a.awaitsPayment).toList();
      if (enAttente.isEmpty || !mounted) return;
      enAttente.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final ad = enAttente.first;

      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(children: [
            Icon(Icons.payments_outlined, color: AppColors.accentOrange),
            SizedBox(width: 10),
            Expanded(child: Text('Paiement en attente')),
          ]),
          content: Text(
            'Votre annonce « ${ad.title} » attend son règlement '
            'pour être mise en ligne. Souhaitez-vous reprendre '
            'l\'opération maintenant ?',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Plus tard')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentOrange,
                  foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reprendre'),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PaymentScreen(adId: ad.id, adTitle: ad.title),
      ));
      if (mounted) _loadAds();
    } catch (_) {
      // La reprise est un confort : une erreur ne doit pas gêner l'accueil.
    }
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
      // Toujours la liste à jour : même résultat que le dashboard admin.
      final all = await AdsService.instance.fetchAll(forceRefresh: true);
      final online = all.where((a) => a.isOnline).toList();
      final featured = online.where((a) => a.isTopAd).toList();
      // Toutes les annonces en ligne (vedettes comprises), plus récentes
      // d'abord, affichées par pages.
      final recent = online;
      final sellers = online
          .map((a) => a.userId.isNotEmpty ? a.userId : a.sellerName)
          .where((s) => s.isNotEmpty)
          .toSet();
      if (!mounted) return;
      setState(() {
        _featuredAds = featured;
        _recentAds = recent;
        _recentPage = 0;
        _statAds = online.length;
        _statSellers = sellers.length;
        _isLoadingAds = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingAds = false;
        _adsError =
            'Impossible de charger les annonces. Vérifiez votre connexion.';
      });
    }
  }

  @override
  void dispose() {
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
                // Cloche de notifications : visible seulement connecté,
                // avec une pastille indiquant les messages non lus.
                if (AuthService.instance.isLoggedIn)
                  StreamBuilder<int>(
                    stream: NotificationsService.instance.unreadCount(),
                    builder: (context, snap) {
                      final n = snap.data ?? 0;
                      return IconButton(
                        tooltip: 'Notifications',
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const NotificationsScreen()),
                        ),
                        icon: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const Icon(Icons.notifications_none_rounded,
                                color: Colors.white, size: 25),
                            if (n > 0)
                              Positioned(
                                right: -3,
                                top: -3,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentOrange,
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(
                                        color: AppColors.primaryGreen,
                                        width: 1.5),
                                  ),
                                  constraints:
                                      const BoxConstraints(minWidth: 17),
                                  child: Text(n > 9 ? '9+' : '$n',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800)),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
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
              await SettingsService.instance.fetch(forceRefresh: true);
              _promoKey.currentState?.reload();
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
                  _buildCategoriesSection(),
                  PromoBanner(key: _promoKey),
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
      // Photo de marché congolais en fond : elle ancre l'application
      // dans son contexte réel. Un voile vert dégradé préserve le
      // contraste du texte blanc et l'identité visuelle de Tic-Tac.
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryGreen, Color(0xFF074A1C)],
        ),
        image: DecorationImage(
          image: AssetImage('assets/images/hero_bg.jpg'),
          fit: BoxFit.cover,
          alignment: Alignment.center,
          opacity: 0.88,
        ),
      ),
      child: Stack(
        children: [
          // Voile vert sur la totalité du hero : il unifie la photo
          // et garantit le contraste du texte blanc. Le contenu
          // (titres, barre de recherche) se pose par-dessus.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.primaryGreen.withValues(alpha: 0.82),
                      const Color(0xFF074A1C).withValues(alpha: 0.70),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Column(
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
          BoxShadow(
              color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            _StatCell(value: _formatStat(_statAds), label: 'Annonces'),
            // Le compteur de vendeurs n'est affiché qu'à partir de 100 :
            // en dessous, le chiffre dessert la crédibilité du marché.
            if (_statSellers >= _kSellersDisplayThreshold) ...[
              const _VDivider(),
              _StatCell(value: _formatStat(_statSellers), label: 'Vendeurs'),
            ],
            const _VDivider(),
            _StatCell(value: '${sampleCategories.length}', label: 'Catégories'),
          ],
        ),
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
                            fontSize: 12, color: AppColors.textLight)),
                  ],
                ),
                if (sampleCategories.length > _kCategoriesPerRow)
                  TextButton(
                    onPressed: () => setState(
                        () => _showAllCategories = !_showAllCategories),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      foregroundColor: AppColors.primaryGreen,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_showAllCategories ? 'Réduire' : 'Tout voir',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 2),
                        AnimatedRotation(
                          turns: _showAllCategories ? 0.5 : 0,
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeInOutCubic,
                          child: const Icon(Icons.keyboard_arrow_down_rounded,
                              size: 18),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          // Une seule ligne par défaut ; « Tout voir » déplie le reste
          // avec une animation douce de la hauteur.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ClipRect(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeInOutCubic,
                alignment: Alignment.topCenter,
                child: CategoryGrid(
                  categories: _showAllCategories
                      ? sampleCategories
                      : sampleCategories.take(_kCategoriesPerRow).toList(),
                  onCategoryTap: (cat) => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ListingScreen(category: cat),
                    ),
                  ),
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
                            fontSize: 11.5, color: AppColors.textLight)),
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
      key: _recentHeaderKey,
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
                  Text('Toutes les annonces',
                      style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.3)),
                  SizedBox(height: 2),
                  Text('Partout en RD Congo',
                      style:
                          TextStyle(fontSize: 12, color: AppColors.textLight)),
                ],
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const ListingScreen(openFilters: true)),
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
              itemCount: _pageAds.length,
              itemBuilder: (_, i) => AdCard(
                ad: _pageAds[i],
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DetailScreen(ad: _pageAds[i]),
                  ),
                ),
              ),
            ),
          if (_pageCount > 1) _buildPager(),
        ],
      ),
    );
  }

  int get _pageCount => (_recentAds.length / _kAdsPerPage).ceil();

  List<AdModel> get _pageAds {
    final start = _recentPage * _kAdsPerPage;
    if (start >= _recentAds.length) return const [];
    final end = (start + _kAdsPerPage).clamp(0, _recentAds.length);
    return _recentAds.sublist(start, end);
  }

  void _goToPage(int page) {
    setState(() => _recentPage = page);
    final ctx = _recentHeaderKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
    }
  }

  /// Navigation entre les pages : ‹ 1 2 3 … ›
  Widget _buildPager() {
    final count = _pageCount;
    final current = _recentPage;
    // Fenêtre de 5 numéros autour de la page courante
    final first = (current - 2).clamp(0, (count - 5).clamp(0, count));
    final last = (first + 4).clamp(0, count - 1);
    Widget numBtn(int i) {
      final sel = i == current;
      return GestureDetector(
        onTap: sel ? null : () => _goToPage(i),
        child: Container(
          width: 36,
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? AppColors.primaryGreen : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: sel ? AppColors.primaryGreen : AppColors.divider),
          ),
          child: Text('${i + 1}',
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: sel ? Colors.white : AppColors.textPrimary)),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: current > 0 ? () => _goToPage(current - 1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
                color: AppColors.primaryGreen,
              ),
              for (var i = first; i <= last; i++) numBtn(i),
              IconButton(
                onPressed:
                    current < count - 1 ? () => _goToPage(current + 1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
                color: AppColors.primaryGreen,
              ),
            ],
          ),
          Text(
              '${_recentAds.length} annonce${_recentAds.length > 1 ? 's' : ''} '
              '· page ${current + 1} / $count',
              style:
                  const TextStyle(fontSize: 11.5, color: AppColors.textLight)),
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
        border:
            Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.12)),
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
                fontSize: 12.5, color: AppColors.textSecondary, height: 1.5),
          ),
          if (!isAdmin) ...[
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () => _openPostAd(context),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Publier ma première annonce',
                  style:
                      TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentOrange,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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
    return GestureDetector(
      onTap: () => showSafetyTips(context),
      child: Container(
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
          border:
              Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.15)),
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
            child: const Icon(Icons.smartphone, color: Colors.white, size: 32),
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
              _NavItem(2, Icons.favorite_border_rounded, Icons.favorite_rounded,
                  'Favoris', _bottomNavIndex, (i) {
                setState(() => _bottomNavIndex = i);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const FavoritesScreen()),
                ).then((_) {
                  if (mounted) setState(() => _bottomNavIndex = 0);
                });
              }),
            _NavItem(3, Icons.support_agent_outlined,
                Icons.support_agent_rounded, 'Contact', _bottomNavIndex, (i) {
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
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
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
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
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
                  child: Text('Numéro WhatsApp non configuré pour le moment.',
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
        'Découvre Tic-Tac, votre place de marché 100% congolais pour acheter '
        'et vendre partout en RDC ! 🇨🇩\n\n'
        'https://play.google.com/store/apps/details?id=com.tictac.annonces');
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
  Future<void> _showLoginSheet(BuildContext context) async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PhoneLoginScreen()),
    );
    if (ok == true && context.mounted) {
      await AuthService.instance.isAdmin();
      if (!context.mounted) return;
      setState(() {});
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AccountScreen()),
      );
    }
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
          content:
              Text('Un compte administrateur ne peut pas publier d\'annonces.'),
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
              errorBuilder: (_, __, ___) => const Icon(Icons.storefront_rounded,
                  color: AppColors.primaryGreen, size: 18),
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
                const SizedBox(height: 10),
                Text(data.subtitle,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.1)),
              ],
            ),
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
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: isActive
                        ? AppColors.primaryGreen
                        : AppColors.textLight)),
          ],
        ),
      ),
    );
  }
}
