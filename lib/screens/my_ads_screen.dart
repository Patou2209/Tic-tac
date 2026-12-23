import 'package:flutter/material.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../services/quota_service.dart';
import '../services/settings_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_image.dart';
import 'post_ad_screen.dart';
import 'payment_screen.dart';

/// Écran "Mes annonces" : liste des annonces de l'utilisateur
/// avec gestion du statut (vendu / occupé / indisponible),
/// modification et suppression.
class MyAdsScreen extends StatefulWidget {
  const MyAdsScreen({super.key});

  @override
  State<MyAdsScreen> createState() => _MyAdsScreenState();
}

class _MyAdsScreenState extends State<MyAdsScreen> {
  List<AdModel> _ads = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final user = AuthService.instance.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _error = 'Vous devez être connecté.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ads = await AdsService.instance.fetchByUser(user.uid);
      if (!mounted) return;
      setState(() {
        _ads = ads;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger vos annonces. Réessayez.';
      });
    }
  }

  Future<void> _changeStatus(AdModel ad) async {
    final status = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text('Changer le statut',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            _statusTile(ctx, AdStatus.active, 'Actif — visible par tous',
                Icons.check_circle_outline_rounded, AppColors.primaryGreen),
            _statusTile(ctx, AdStatus.sold, 'Vendu',
                Icons.sell_outlined, Colors.blueGrey),
            _statusTile(ctx, AdStatus.occupied, 'Occupé / Réservé',
                Icons.lock_clock_outlined, AppColors.accentOrange),
            _statusTile(ctx, AdStatus.unavailable, 'Indisponible',
                Icons.block_rounded, Colors.red),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (status == null || status == ad.status) return;

    final err = await AdsService.instance.updateStatus(ad.id, status);
    if (!mounted) return;
    if (err != null) {
      _snack(err, error: true);
      return;
    }
    _snack('Statut mis à jour : ${AdStatus.label(status)}');
    _load();
  }

  static Widget _statusTile(BuildContext ctx, String value, String label,
      IconData icon, Color color) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(label,
          style:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      onTap: () => Navigator.of(ctx).pop(value),
    );
  }

  Future<void> _delete(AdModel ad) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Supprimer l\'annonce ?',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Text(
            '« ${ad.title} » sera définitivement supprimée. Cette action est irréversible.',
            style: const TextStyle(fontSize: 13.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Supprimer',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final err = await AdsService.instance.deleteAd(ad.id);
    if (!mounted) return;
    if (err != null) {
      _snack(err, error: true);
      return;
    }
    _snack('Annonce supprimée.');
    _load();
  }

  Future<void> _edit(AdModel ad) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PostAdScreen(editAd: ad)),
    );
    if (updated == true) _load();
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Colors.red : AppColors.primaryGreen,
    ));
  }

  Color _statusColor(String status) {
    switch (status) {
      case AdStatus.sold:
        return Colors.blueGrey;
      case AdStatus.occupied:
        return AppColors.accentOrange;
      case AdStatus.unavailable:
        return Colors.red;
      default:
        return AppColors.primaryGreen;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text('Mes annonces',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _errorView()
                : _ads.isEmpty
                    ? _emptyView()
                    : RefreshIndicator(
                        onRefresh: _load,
                        color: AppColors.primaryGreen,
                        child: ListView.separated(
                          physics:
                              const AlwaysScrollableScrollPhysics(),
                          padding:
                              const EdgeInsets.fromLTRB(16, 14, 16, 24),
                          itemCount: _ads.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 12),
                          itemBuilder: (_, i) => _adTile(_ads[i]),
                        ),
                      ),
      ),
    );
  }

  Widget _adTile(AdModel ad) {
    final color = _statusColor(ad.status);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 84,
                    height: 84,
                    child: AdImage(ad.imageUrl, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ad.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text(ad.priceDisplay,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryGreen)),
                      const SizedBox(height: 6),
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.circle, size: 7, color: color),
                              const SizedBox(width: 5),
                              Text(ad.statusLabel,
                                  style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: color)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(ad.timeAgo,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textLight)),
                        ),
                      ]),
                      const SizedBox(height: 5),
                      // ── Expiration ──
                      Row(children: [
                        if (ad.paymentStatus == AdPayment.pending)
                          _miniBadge('Paiement requis',
                              AppColors.accentOrange,
                              Icons.payments_outlined)
                        else if (ad.paymentStatus == AdPayment.reviewing)
                          _miniBadge('En validation', Colors.blue,
                              Icons.hourglass_top_rounded)
                        else if (ad.isExpired)
                          _miniBadge('Expirée', Colors.red,
                              Icons.timer_off_rounded)
                        else
                          _miniBadge('${ad.daysLeft}j restants',
                              AppColors.textSecondary,
                              Icons.schedule_rounded),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          Row(
            children: [
              if (ad.paymentStatus == AdPayment.pending)
                _actionBtn(Icons.payments_rounded, 'Payer',
                    AppColors.accentOrange, () => _pay(ad))
              else if (ad.isExpired)
                _actionBtn(Icons.autorenew_rounded, 'Renouveler',
                    AppColors.badgeOnline, () => _renew(ad))
              else
                _actionBtn(Icons.swap_horiz_rounded, 'Statut',
                    AppColors.primaryGreen, () => _changeStatus(ad)),
              _vDivider(),
              _actionBtn(Icons.edit_outlined, 'Modifier',
                  AppColors.textSecondary, () => _edit(ad)),
              _vDivider(),
              _actionBtn(Icons.delete_outline_rounded, 'Supprimer',
                  Colors.red, () => _delete(ad)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniBadge(String text, Color color, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: color)),
            ),
          ],
        ),
      );

  /// Renouvelle une annonce expirée (durée configurée par l'admin).
  /// Un renouvellement compte comme une nouvelle publication : il utilise
  /// une annonce du quota gratuit ; une fois ce quota épuisé, le
  /// renouvellement reste possible mais devient payant.
  /// Ouvre l'écran de règlement d'une annonce en attente de paiement.
  Future<void> _pay(AdModel ad) async {
    final done = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => PaymentScreen(adId: ad.id, adTitle: ad.title),
    ));
    if (done == true && mounted) _load();
  }

  Future<void> _renew(AdModel ad) async {
    final quota = await QuotaService.instance.status();
    final settings = await SettingsService.instance.fetch();
    if (!mounted) return;
    if (!quota.canPublishFree) {
      // Quota gratuit épuisé : le renouvellement reste possible, il devient
      // payant. On redirige vers le règlement Mobile Money.
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Renouvellement payant'),
          content: Text(
              'Vos ${quota.allowance} annonces gratuites sont utilisées. '
              'Le renouvellement de « ${ad.title} » est payant '
              '(${settings.adPriceFc.toStringAsFixed(0)} FC). Souhaitez-vous '
              'procéder au règlement maintenant ?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Plus tard')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentOrange,
                  foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Payer'),
            ),
          ],
        ),
      );
      if (go == true && mounted) await _pay(ad);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.autorenew_rounded, color: AppColors.badgeOnline),
          SizedBox(width: 10),
          Expanded(child: Text('Renouveler l\'annonce ?')),
        ]),
        content: Text('« ${ad.title} » sera renouvelée pour '
            '${settings.adValidityDays} jours et réapparaîtra en ligne.'
            '${quota.promo ? '' : '\n\nCela utilise 1 annonce de votre quota '
                '(${quota.remaining} restante${quota.remaining > 1 ? 's' : ''}).'}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.badgeOnline,
                  foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Renouveler')),
        ],
      ),
    );
    if (ok != true) return;
    final err = await AdsService.instance.renewAd(ad.id);
    if (err == null && !quota.promo) {
      await QuotaService.instance.consumeOne(quota);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(err ?? 'Annonce renouvelée avec succès !'),
      backgroundColor: err == null ? AppColors.primaryGreen : Colors.red,
    ));
    if (err == null) _load();
  }

  Widget _vDivider() =>
      Container(width: 1, height: 28, color: AppColors.divider);

  Widget _actionBtn(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.primaryGreen.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.inventory_2_outlined,
                  size: 46, color: AppColors.primaryGreen),
            ),
            const SizedBox(height: 18),
            const Text('Aucune annonce publiée',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
                'Publiez votre première annonce avec le bouton « Publier » de l\'accueil.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 48, color: Colors.red),
            const SizedBox(height: 14),
            Text(_error ?? 'Erreur',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Réessayer'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
