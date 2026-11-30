import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/promotions_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import 'ad_image.dart';

/// Bannière sponsorisée discrète de l'accueil.
///
/// - Une seule bannière compacte, clairement marquée « Sponsorisé ».
/// - Défilement automatique lent (délai configurable par l'admin).
/// - L'utilisateur peut la masquer (jusqu'au prochain lancement de l'app).
/// - Rien n'est affiché s'il n'y a aucune publicité en ligne.
class PromoBanner extends StatefulWidget {
  const PromoBanner({super.key});

  /// Masquée par l'utilisateur pendant cette session.
  static bool _dismissed = false;

  @override
  State<PromoBanner> createState() => PromoBannerState();
}

class PromoBannerState extends State<PromoBanner> {
  List<Promotion> _promos = [];
  int _index = 0;
  Duration _rotation = const Duration(seconds: 6);
  final PageController _page = PageController();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  /// Recharge les publicités (appelé au rafraîchissement de l'accueil).
  Future<void> reload() async {
    if (PromoBanner._dismissed) return;
    final settings = await SettingsService.instance.fetch();
    final promos = settings.promotionsEnabled
        ? await PromotionsService.instance.fetchLive()
        : <Promotion>[];
    if (!mounted) return;
    setState(() {
      _promos = promos;
      _index = 0;
      _rotation = Duration(
          seconds: settings.promotionsRotationSeconds.clamp(3, 60));
    });
    if (_page.hasClients) _page.jumpToPage(0);
    _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (_promos.length < 2) return;
    _timer = Timer.periodic(_rotation, (_) {
      if (!mounted || !_page.hasClients) return;
      final next = (_index + 1) % _promos.length;
      _page.animateToPage(next,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut);
    });
  }

  Future<void> _open(Promotion p) async {
    final link = p.link.trim();
    if (link.isEmpty) return;
    Uri? uri;
    if (link.startsWith('http://') || link.startsWith('https://')) {
      uri = Uri.tryParse(link);
    } else {
      final digits = link.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.isNotEmpty) uri = Uri.parse('https://wa.me/$digits');
    }
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (PromoBanner._dismissed || _promos.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 112,
          child: Stack(
            children: [
              PageView.builder(
                controller: _page,
                itemCount: _promos.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) => _PromoSlide(
                  promo: _promos[i],
                  onTap: () => _open(_promos[i]),
                ),
              ),
              // Mention « Sponsorisé »
              Positioned(
                top: 8,
                left: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('Sponsorisé',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3)),
                ),
              ),
              // Masquer
              Positioned(
                top: 4,
                right: 4,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    _timer?.cancel();
                    setState(() => PromoBanner._dismissed = true);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.3),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close_rounded,
                        size: 14, color: Colors.white),
                  ),
                ),
              ),
              if (_promos.length > 1)
                Positioned(
                  bottom: 8,
                  right: 12,
                  child: Row(
                    children: List.generate(
                      _promos.length,
                      (i) => AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.only(left: 4),
                        width: _index == i ? 14 : 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: _index == i
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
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

class _PromoSlide extends StatelessWidget {
  final Promotion promo;
  final VoidCallback onTap;
  const _PromoSlide({required this.promo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasImage = promo.image.isNotEmpty;
    final color = Color(promo.colorValue);
    return GestureDetector(
      onTap: promo.link.isEmpty ? null : onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasImage)
            AdImage(promo.image, fit: BoxFit.cover)
          else
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color, Color.lerp(color, Colors.black, 0.25)!],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          // Voile pour la lisibilité du texte
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.black.withValues(alpha: hasImage ? 0.6 : 0.1),
                  Colors.black.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 26, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (promo.title.isNotEmpty)
                  Text(promo.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800)),
                if (promo.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(promo.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 12)),
                ],
                if (promo.link.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.accentOrange,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                        promo.ctaLabel.isEmpty ? 'Découvrir' : promo.ctaLabel,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
