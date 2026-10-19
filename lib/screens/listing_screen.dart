import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../widgets/ad_card.dart';
import 'detail_screen.dart';

// ─── Extended sample data for listing (repli local) ─────────────────────────────
final List<AdModel> allAds = [
  ...sampleFeaturedAds,
  ...sampleRecentAds,
  AdModel(
    id: 'l1',
    title: 'Honda CRV 2019 — Automatique, 4x4',
    price: 28000000,
    location: 'Kinshasa, Ngaliema',
    timeAgo: 'il y a 1h',
    imageUrl: 'https://images.unsplash.com/photo-1533473359331-0135ef1b58bf?w=500&q=80',
    category: 'Véhicules',
    isVerified: true,
    sellerName: 'Auto-Congo Import',
  ),
  AdModel(
    id: 'l2',
    title: 'Appartement 3 pièces à louer — Gombe',
    price: 800000,
    location: 'Kinshasa, Gombe',
    timeAgo: 'il y a 2h',
    imageUrl: 'https://images.unsplash.com/photo-1560448204-e02f11c3d0e2?w=500&q=80',
    category: 'Immobilier',
    isAvailableOnline: true,
    sellerName: 'Immo Elite',
  ),
  AdModel(
    id: 'l3',
    title: 'Climatiseur Samsung 12000 BTU — Neuf',
    price: 950000,
    location: 'Kinshasa, Limete',
    timeAgo: 'il y a 4h',
    imageUrl: 'https://images.unsplash.com/photo-1585771724684-38269d6639fd?w=500&q=80',
    category: 'Électronique',
    isUrgent: true,
    sellerName: 'Cool Tech KIN',
  ),
  AdModel(
    id: 'l4',
    title: 'Terrain 1000 m² — Ngaliema, titre foncier',
    price: 120000000,
    location: 'Kinshasa, Ngaliema',
    timeAgo: 'il y a 6h',
    imageUrl: 'https://images.unsplash.com/photo-1500382017468-9049fed747ef?w=500&q=80',
    category: 'Immobilier',
    isTopAd: true,
    isVerified: true,
    sellerName: 'Foncier Congo',
  ),
  AdModel(
    id: 'l5',
    title: 'Plombier expérimenté — Kinshasa',
    isNegotiable: true,
    location: 'Kinshasa, tous quartiers',
    timeAgo: 'il y a 8h',
    imageUrl: 'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=500&q=80',
    category: 'Services',
    sellerName: 'Jean-Baptiste K.',
  ),
  AdModel(
    id: 'l6',
    title: 'Réfrigérateur LG 350L — Double porte',
    price: 1200000,
    location: 'Lubumbashi, Centre',
    timeAgo: 'il y a 3h',
    imageUrl: 'https://images.unsplash.com/photo-1584568694244-14fbdf83bd30?w=500&q=80',
    category: 'Maison & Jardin',
    sellerName: 'Electro Katanga',
  ),
  AdModel(
    id: 'l7',
    title: 'Costume 3 pièces homme — Taille 52',
    price: 120000,
    location: 'Kinshasa, Kasa-Vubu',
    timeAgo: 'il y a 5h',
    imageUrl: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=500&q=80',
    category: 'Mode',
    sellerName: 'Patrick M.',
  ),
  AdModel(
    id: 'l8',
    title: 'Vélo électrique — 250W, peu utilisé',
    price: 1800000,
    location: 'Goma, Centre',
    timeAgo: 'il y a 7h',
    imageUrl: 'https://images.unsplash.com/photo-1571068316344-75bc76f77890?w=500&q=80',
    category: 'Sports & Loisirs',
    isUrgent: true,
    sellerName: 'Vélo Goma Shop',
  ),
];

// ═══════════════════════════════════════════════════════════════════════════════
//  LISTING SCREEN
// ═══════════════════════════════════════════════════════════════════════════════
class ListingScreen extends StatefulWidget {
  final CategoryModel? category;
  final String? searchQuery;

  const ListingScreen({super.key, this.category, this.searchQuery});

  @override
  State<ListingScreen> createState() => _ListingScreenState();
}

class _ListingScreenState extends State<ListingScreen> {
  bool _isGrid = true;
  String _sortBy = 'recent';
  final Set<String> _activeFilters = {};
  RangeValues _priceRange = const RangeValues(0, 200000000);
  String? _selectedCategory;
  final TextEditingController _searchCtrl = TextEditingController();

  static const _sortOptions = [
    ('recent', 'Plus récentes'),
    ('price_asc', 'Prix croissant'),
    ('price_desc', 'Prix décroissant'),
    ('verified', 'Vendeurs vérifiés'),
  ];

  final List<String> _conditionFilters = [
    'Neuf', 'Très bon état', 'Bon état', 'Usagé', 'Pour pièces',
  ];
  final List<String> _sellerFilters = ['Particulier', 'Professionnel', 'Vérifié'];

  List<AdModel> _sourceAds = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _searchCtrl.text = widget.searchQuery ?? '';
    _selectedCategory = widget.category?.name;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAds());
  }

  Future<void> _loadAds() async {
    try {
      final ads = await AdsService.instance.fetchAll();
      if (mounted) {
        setState(() {
          _sourceAds = ads;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _sourceAds = allAds; // repli local
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<AdModel> get _filteredAds {
    var ads = _sourceAds.where((ad) {
      if (_selectedCategory != null && _selectedCategory!.isNotEmpty) {
        if (ad.category != _selectedCategory) return false;
      }
      if (_searchCtrl.text.isNotEmpty) {
        if (!ad.title.toLowerCase().contains(_searchCtrl.text.toLowerCase())) {
          return false;
        }
      }
      if (ad.price != null) {
        if (ad.price! < _priceRange.start || ad.price! > _priceRange.end) {
          return false;
        }
      }
      return true;
    }).toList();

    switch (_sortBy) {
      case 'price_asc':
        ads.sort((a, b) => (a.price ?? 0).compareTo(b.price ?? 0));
      case 'price_desc':
        ads.sort((a, b) => (b.price ?? 0).compareTo(a.price ?? 0));
      case 'verified':
        ads.sort((a, b) => b.isVerified ? 1 : -1);
      default:
        break;
    }
    return ads;
  }

  // ═══════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final ads = _filteredAds;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopBar(),
            _buildSearchRow(),
            _buildFilterChips(),
            _buildResultsHeader(ads.length),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                          color: AppColors.primaryGreen, strokeWidth: 2.5))
                  : ads.isEmpty
                      ? _buildEmpty()
                      : _buildAdsList(ads),
            ),
          ],
        ),
      ),
    );
  }

  // ── Top bar ────────────────────────────────────────────────────
  Widget _buildTopBar() {
    final title = _selectedCategory ?? widget.searchQuery ?? 'Toutes les annonces';
    return Container(
      color: AppColors.primaryGreen,
      padding: const EdgeInsets.fromLTRB(4, 6, 8, 10),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Sort button
          GestureDetector(
            onTap: () => _showSortSheet(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.sort_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    _sortOptions
                        .firstWhere((s) => s.$1 == _sortBy,
                            orElse: () => _sortOptions.first)
                        .$2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 3),
                  const Icon(Icons.keyboard_arrow_down,
                      color: Colors.white, size: 16),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Grid / List toggle
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ToggleBtn(
                  icon: Icons.grid_view_rounded,
                  active: _isGrid,
                  onTap: () => setState(() => _isGrid = true),
                ),
                _ToggleBtn(
                  icon: Icons.view_list_rounded,
                  active: !_isGrid,
                  onTap: () => setState(() => _isGrid = false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Search row ─────────────────────────────────────────────────
  Widget _buildSearchRow() {
    return Container(
      color: AppColors.primaryGreen,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  const Icon(Icons.search, color: AppColors.textLight, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Rechercher dans les annonces…',
                        hintStyle: TextStyle(
                            color: AppColors.textLight, fontSize: 13.5),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      style: const TextStyle(
                          fontSize: 13.5, color: AppColors.textPrimary),
                    ),
                  ),
                  if (_searchCtrl.text.isNotEmpty)
                    GestureDetector(
                      onTap: () => setState(() => _searchCtrl.clear()),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(Icons.close, size: 18,
                            color: AppColors.textLight),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Filter button
          GestureDetector(
            onTap: () => _showFilterSheet(),
            child: Container(
              height: 42,
              width: 42,
              decoration: BoxDecoration(
                color: _activeFilters.isNotEmpty
                    ? AppColors.accentOrange
                    : Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(Icons.tune_rounded,
                      color: _activeFilters.isNotEmpty
                          ? Colors.white
                          : Colors.white,
                      size: 20),
                  if (_activeFilters.isNotEmpty)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Active filter chips ─────────────────────────────────────────
  Widget _buildFilterChips() {
    if (_activeFilters.isEmpty && _selectedCategory == null) {
      return const SizedBox.shrink();
    }
    return Container(
      color: Colors.white,
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          if (_selectedCategory != null)
            _ActiveChip(
              label: _selectedCategory!,
              onRemove: () => setState(() => _selectedCategory = null),
            ),
          ..._activeFilters.map((f) => Padding(
                padding: const EdgeInsets.only(left: 6),
                child: _ActiveChip(
                  label: f,
                  onRemove: () => setState(() => _activeFilters.remove(f)),
                ),
              )),
          if (_activeFilters.isNotEmpty || _selectedCategory != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: GestureDetector(
                onTap: () => setState(() {
                  _activeFilters.clear();
                  _selectedCategory = null;
                }),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.badgeUrgent),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text('Effacer tout',
                      style: TextStyle(
                          color: AppColors.badgeUrgent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Results header ──────────────────────────────────────────────
  Widget _buildResultsHeader(int count) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: Row(
        children: [
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: '$count ',
                  style: const TextStyle(
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const TextSpan(
                  text: 'annonce',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                  ),
                ),
                if (count > 1)
                  const TextSpan(
                    text: 's',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13.5,
                    ),
                  ),
                const TextSpan(
                  text: ' trouvée',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                  ),
                ),
                if (count > 1)
                  const TextSpan(
                    text: 's',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13.5,
                    ),
                  ),
              ],
            ),
          ),
          const Spacer(),
          // Category quick filter
          GestureDetector(
            onTap: () => _showCategorySheet(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primaryGreen.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: AppColors.primaryGreen.withValues(alpha: 0.2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.category_outlined,
                      size: 14, color: AppColors.primaryGreen),
                  const SizedBox(width: 4),
                  Text(
                    _selectedCategory ?? 'Catégorie',
                    style: const TextStyle(
                      color: AppColors.primaryGreen,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Ads list ────────────────────────────────────────────────────
  Widget _buildAdsList(List<AdModel> ads) {
    if (_isGrid) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 100),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.68,
          crossAxisSpacing: 9,
          mainAxisSpacing: 9,
        ),
        itemCount: ads.length,
        itemBuilder: (_, i) => GestureDetector(
          onTap: () => _openDetail(ads[i]),
          child: AdCard(ad: ads[i]),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 100),
      itemCount: ads.length,
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: GestureDetector(
          onTap: () => _openDetail(ads[i]),
          child: _ListAdCard(ad: ads[i]),
        ),
      ),
    );
  }

  // ── Empty ───────────────────────────────────────────────────────
  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded,
              size: 64, color: AppColors.textLight.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
          const Text('Aucune annonce trouvée',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          const Text('Essayez des mots-clés différents\nou modifiez vos filtres',
              style: TextStyle(fontSize: 13.5, color: AppColors.textLight),
              textAlign: TextAlign.center),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => setState(() {
              _searchCtrl.clear();
              _activeFilters.clear();
              _selectedCategory = null;
            }),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Réinitialiser'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryGreen,
              side: const BorderSide(color: AppColors.primaryGreen),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  // ── Navigation ──────────────────────────────────────────────────
  void _openDetail(AdModel ad) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DetailScreen(ad: ad)),
    );
  }

  // ── Sort bottom sheet ───────────────────────────────────────────
  void _showSortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _SheetHandle(),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Trier par',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary)),
                ),
              ),
              const Divider(height: 1),
              ..._sortOptions.map((s) => ListTile(
                    leading: Icon(
                      s.$1 == _sortBy
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: s.$1 == _sortBy
                          ? AppColors.primaryGreen
                          : AppColors.textLight,
                      size: 20,
                    ),
                    title: Text(s.$2,
                        style: TextStyle(
                            fontWeight: s.$1 == _sortBy
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: s.$1 == _sortBy
                                ? AppColors.primaryGreen
                                : AppColors.textPrimary,
                            fontSize: 14.5)),
                    onTap: () {
                      setState(() => _sortBy = s.$1);
                      Navigator.pop(context);
                    },
                  )),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  // ── Filter bottom sheet ─────────────────────────────────────────
  void _showFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(
        activeFilters: _activeFilters,
        priceRange: _priceRange,
        conditionFilters: _conditionFilters,
        sellerFilters: _sellerFilters,
        onApply: (filters, range) {
          setState(() {
            _activeFilters
              ..clear()
              ..addAll(filters);
            _priceRange = range;
          });
        },
      ),
    );
  }

  // ── Category sheet ──────────────────────────────────────────────
  void _showCategorySheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _SheetHandle(),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Catégorie',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary)),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  _selectedCategory == null
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: _selectedCategory == null
                      ? AppColors.primaryGreen
                      : AppColors.textLight,
                  size: 20,
                ),
                title: const Text('Toutes les catégories',
                    style: TextStyle(fontSize: 14.5)),
                onTap: () {
                  setState(() => _selectedCategory = null);
                  Navigator.pop(context);
                },
              ),
              ...sampleCategories.map((cat) {
                final sel = _selectedCategory == cat.name;
                return ListTile(
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(cat.colorValue).withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(cat.icon,
                        color: Color(cat.colorValue), size: 18),
                  ),
                  title: Text(cat.name,
                      style: TextStyle(
                          fontWeight:
                              sel ? FontWeight.w700 : FontWeight.w500,
                          color: sel
                              ? AppColors.primaryGreen
                              : AppColors.textPrimary,
                          fontSize: 14.5)),
                  trailing: sel
                      ? const Icon(Icons.check_rounded,
                          color: AppColors.primaryGreen, size: 20)
                      : null,
                  onTap: () {
                    setState(() => _selectedCategory = cat.name);
                    Navigator.pop(context);
                  },
                );
              }),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
//  LIST VIEW AD CARD (horizontal, for list mode)
// ════════════════════════════════════════════════════════════════════
class _ListAdCard extends StatefulWidget {
  final AdModel ad;
  const _ListAdCard({required this.ad});

  @override
  State<_ListAdCard> createState() => _ListAdCardState();
}

class _ListAdCardState extends State<_ListAdCard> {
  bool _fav = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 118,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.hardEdge,
      child: Row(
        children: [
          // Image
          Stack(
            children: [
              SizedBox(
                width: 118,
                height: 118,
                child: Image.network(
                  widget.ad.imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: const Color(0xFFF0F0F0),
                    child: const Center(
                      child: Icon(Icons.image_not_supported_outlined,
                          color: AppColors.textLight, size: 28),
                    ),
                  ),
                ),
              ),
              if (widget.ad.isUrgent)
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 3),
                    decoration: const BoxDecoration(
                      color: AppColors.badgeUrgent,
                      borderRadius:
                          BorderRadius.only(bottomRight: Radius.circular(8)),
                    ),
                    child: const Text('URGENT',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
            ],
          ),
          // Content
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Title + Fav
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          widget.ad.title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                            height: 1.3,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => setState(() => _fav = !_fav),
                        child: Icon(
                          _fav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: _fav ? Colors.red : AppColors.textLight,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  // Price
                  Text(
                    widget.ad.priceDisplay,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primaryGreen,
                      letterSpacing: -0.3,
                    ),
                  ),
                  // Location + badges row
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined,
                          size: 12, color: AppColors.textLight),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Text(
                          widget.ad.location,
                          style: const TextStyle(
                              fontSize: 11.5, color: AppColors.textLight),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Icon(Icons.access_time_outlined,
                          size: 11, color: AppColors.textLight),
                      const SizedBox(width: 3),
                      Text(widget.ad.timeAgo,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textLight)),
                      const Spacer(),
                      if (widget.ad.isVerified)
                        Row(children: const [
                          Icon(Icons.verified_rounded,
                              size: 13, color: AppColors.badgeVerified),
                          SizedBox(width: 3),
                          Text('Vérifié',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.badgeVerified,
                                  fontWeight: FontWeight.w600)),
                        ]),
                      if (widget.ad.isTopAd)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.badgeTopAd
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('TOP',
                              style: TextStyle(
                                  color: AppColors.badgeTopAd,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
//  FILTER SHEET
// ════════════════════════════════════════════════════════════════════
class _FilterSheet extends StatefulWidget {
  final Set<String> activeFilters;
  final RangeValues priceRange;
  final List<String> conditionFilters;
  final List<String> sellerFilters;
  final void Function(Set<String>, RangeValues) onApply;

  const _FilterSheet({
    required this.activeFilters,
    required this.priceRange,
    required this.conditionFilters,
    required this.sellerFilters,
    required this.onApply,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late Set<String> _filters;
  late RangeValues _range;

  @override
  void initState() {
    super.initState();
    _filters = Set.from(widget.activeFilters);
    _range = widget.priceRange;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SheetHandle(),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Filtres',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary)),
                  TextButton(
                    onPressed: () =>
                        setState(() => _filters = {}),
                    child: const Text('Réinitialiser',
                        style: TextStyle(
                            color: AppColors.badgeUrgent,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Price range
                    _FilterSection(
                      title: 'Fourchette de prix (FC)',
                      child: Column(
                        children: [
                          RangeSlider(
                            values: _range,
                            min: 0,
                            max: 200000000,
                            divisions: 40,
                            activeColor: AppColors.primaryGreen,
                            inactiveColor: AppColors.divider,
                            labels: RangeLabels(
                              _formatPrice(_range.start),
                              _formatPrice(_range.end),
                            ),
                            onChanged: (v) => setState(() => _range = v),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(_formatPrice(_range.start),
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w600)),
                                Text(_formatPrice(_range.end),
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Condition
                    _FilterSection(
                      title: 'État du produit',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: widget.conditionFilters.map((c) {
                          final sel = _filters.contains(c);
                          return GestureDetector(
                            onTap: () => setState(() {
                              sel ? _filters.remove(c) : _filters.add(c);
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: sel
                                    ? AppColors.primaryGreen
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: sel
                                      ? AppColors.primaryGreen
                                      : AppColors.divider,
                                ),
                              ),
                              child: Text(c,
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: sel
                                          ? Colors.white
                                          : AppColors.textPrimary)),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Seller type
                    _FilterSection(
                      title: 'Type de vendeur',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: widget.sellerFilters.map((s) {
                          final sel = _filters.contains(s);
                          return GestureDetector(
                            onTap: () => setState(() {
                              sel ? _filters.remove(s) : _filters.add(s);
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: sel
                                    ? AppColors.primaryGreen
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: sel
                                      ? AppColors.primaryGreen
                                      : AppColors.divider,
                                ),
                              ),
                              child: Text(s,
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: sel
                                          ? Colors.white
                                          : AppColors.textPrimary)),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            // Apply button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () {
                    widget.onApply(_filters, _range);
                    Navigator.pop(context);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13)),
                  ),
                  child: Text(
                    'Voir les résultats${_filters.isNotEmpty ? ' (${_filters.length} filtre${_filters.length > 1 ? 's' : ''})' : ''}',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatPrice(double v) {
    final i = v.toInt();
    final formatted = i.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return '$formatted FC';
  }
}

// ── helpers ────────────────────────────────────────────────────────
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Center(
          child: Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      );
}

class _ActiveChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;
  const _ActiveChip({required this.label, required this.onRemove});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.primaryGreen.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border:
              Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: const TextStyle(
                    color: AppColors.primaryGreen,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
            const SizedBox(width: 5),
            GestureDetector(
              onTap: onRemove,
              child: const Icon(Icons.close_rounded,
                  size: 14, color: AppColors.primaryGreen),
            ),
          ],
        ),
      );
}

class _FilterSection extends StatelessWidget {
  final String title;
  final Widget child;
  const _FilterSection({required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          const SizedBox(height: 12),
          child,
        ],
      );
}

class _ToggleBtn extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _ToggleBtn(
      {required this.icon, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: active ? Colors.white.withValues(alpha: 0.25) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      );
}
