import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_card.dart';
import 'detail_screen.dart';

/// Profil public d'un vendeur / recruteur : informations reelles
/// (nom, ville, membre depuis, badge certifie) et ses annonces en ligne.
class SellerProfileScreen extends StatefulWidget {
  final AdModel ad; // annonce d'origine (donne userId + sellerName)
  const SellerProfileScreen({super.key, required this.ad});

  @override
  State<SellerProfileScreen> createState() => _SellerProfileScreenState();
}

class _SellerProfileScreenState extends State<SellerProfileScreen> {
  Map<String, dynamic>? _profile;
  List<AdModel> _ads = [];
  bool _loading = true;

  bool get _isRecruiter => widget.ad.category == 'Emploi';

  String get _sellerName {
    final n = (_profile?['name'] as String?) ?? '';
    if (n.isNotEmpty) return n;
    return widget.ad.sellerName.isNotEmpty
        ? widget.ad.sellerName
        : (_isRecruiter ? 'Recruteur' : 'Vendeur particulier');
  }

  bool get _isCertified => (_profile?['is_certified'] as bool?) ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    Map<String, dynamic>? profile;
    List<AdModel> ads = [];
    try {
      // Profil Firestore du vendeur (si l'annonce a un userId)
      if (widget.ad.userId.isNotEmpty) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.ad.userId)
            .get();
        profile = doc.data();
      }
      // Toutes ses annonces en ligne
      final all = await AdsService.instance.fetchAll();
      ads = all.where((a) {
        if (!a.isOnline) return false;
        if (widget.ad.userId.isNotEmpty) {
          return a.userId == widget.ad.userId;
        }
        return a.sellerName == widget.ad.sellerName;
      }).toList();
      ads.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _ads = ads;
      _loading = false;
    });
  }

  String get _memberSince {
    final created = _profile?['created_at'];
    if (created is Timestamp) {
      final d = created.toDate();
      const months = [
        'janvier',
        'février',
        'mars',
        'avril',
        'mai',
        'juin',
        'juillet',
        'août',
        'septembre',
        'octobre',
        'novembre',
        'décembre'
      ];
      return '${months[d.month - 1]} ${d.year}';
    }
    return '-';
  }

  String get _mainLocation {
    if (_ads.isNotEmpty) return _ads.first.location.split(',').first.trim();
    return widget.ad.location.split(',').first.trim();
  }

  @override
  Widget build(BuildContext context) {
    final initials = _sellerName.trim().isNotEmpty
        ? _sellerName.trim().split(' ').map((w) => w[0]).take(2).join()
        : 'VD';
    final catColor = AppColors.primaryGreen;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        title: Text(_isRecruiter ? 'Profil du recruteur' : 'Profil du vendeur',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: AppColors.primaryGreen,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  // ── En-tete profil ──
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                catColor,
                                catColor.withValues(alpha: 0.6)
                              ],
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
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                _sellerName,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (_isCertified) ...[
                              const SizedBox(width: 6),
                              const Icon(Icons.verified_rounded,
                                  size: 20, color: Color(0xFF1976D2)),
                            ],
                          ],
                        ),
                        if (_isCertified)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1976D2)
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text(
                                'Utilisateur certifié Tic-Tac',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1976D2)),
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        // ── Stats reelles ──
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              children: [
                                _stat('${_ads.length}',
                                    _ads.length > 1 ? 'Annonces' : 'Annonce'),
                                const VerticalDivider(
                                    width: 1,
                                    color: AppColors.divider,
                                    indent: 4,
                                    endIndent: 4),
                                _stat(_memberSince, 'Membre depuis'),
                                const VerticalDivider(
                                    width: 1,
                                    color: AppColors.divider,
                                    indent: 4,
                                    endIndent: 4),
                                _stat(_mainLocation, 'Localisation'),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // ── Ses annonces ──
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isRecruiter
                              ? 'Offres publiées (${_ads.length})'
                              : 'Annonces en ligne (${_ads.length})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_ads.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                'Aucune annonce en ligne pour le moment.',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary),
                              ),
                            ),
                          )
                        else
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 0.68,
                            ),
                            itemCount: _ads.length,
                            itemBuilder: (_, i) => AdCard(
                              ad: _ads[i],
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => DetailScreen(ad: _ads[i])),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _stat(String value, String label) => Expanded(
        child: Column(
          children: [
            Text(value,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(
                    fontSize: 10.5, color: AppColors.textLight)),
          ],
        ),
      );
}
