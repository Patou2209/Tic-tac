import 'package:flutter/material.dart';

import '../models/ad_model.dart';
import '../services/admin_service.dart';
import '../services/wallet_service.dart';
import '../theme/app_theme.dart';

/// Tableau de bord de synthèse : l'essentiel de l'activité en un écran.
///
/// Pensé pour être lu en quelques secondes : des chiffres clés en haut,
/// puis la répartition des annonces et l'activité financière.
class AdminStatsTab extends StatefulWidget {
  final List<AdModel> ads;
  const AdminStatsTab({super.key, required this.ads});

  @override
  State<AdminStatsTab> createState() => _AdminStatsTabState();
}

class _AdminStatsTabState extends State<AdminStatsTab> {
  int _users = 0;
  int _topUpsPending = 0;
  double _topUpsCredited = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final users = await AdminService.instance.usersCount();
      final pending = await WalletService.instance.pendingTopUps();
      final credited = await WalletService.instance.totalCredited();
      if (!mounted) return;
      setState(() {
        _users = users;
        _topUpsPending = pending.length;
        _topUpsCredited = credited;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    final ads = widget.ads;
    final enLigne = ads.where((a) => a.isOnline).length;
    final attente = ads.where((a) => a.awaitsPayment).length;
    final expirees = ads.where((a) => a.isExpired).length;

    final maintenant = DateTime.now();
    final jour = ads
        .where((a) => maintenant.difference(a.createdAt).inHours < 24)
        .length;
    final semaine =
        ads.where((a) => maintenant.difference(a.createdAt).inDays < 7).length;

    // Répartition par catégorie, de la plus fournie à la plus rare.
    final parCategorie = <String, int>{};
    for (final a in ads) {
      parCategorie[a.category] = (parCategorie[a.category] ?? 0) + 1;
    }
    final categories = parCategorie.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Répartition par ville : utile pour savoir où porter les efforts.
    final parVille = <String, int>{};
    for (final a in ads) {
      parVille[a.location] = (parVille[a.location] ?? 0) + 1;
    }
    final villes = parVille.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _titre('Vue d\'ensemble'),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: _kpi('Annonces en ligne', '$enLigne',
                    Icons.public_rounded, AppColors.primaryGreen)),
            const SizedBox(width: 10),
            Expanded(
                child: _kpi('Membres inscrits', '$_users',
                    Icons.people_alt_rounded, const Color(0xFF1565C0))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: _kpi('En attente de paiement', '$attente',
                    Icons.hourglass_bottom_rounded, AppColors.accentOrange)),
            const SizedBox(width: 10),
            Expanded(
                child: _kpi('Annonces expirées', '$expirees',
                    Icons.schedule_rounded, Colors.blueGrey)),
          ]),
          const SizedBox(height: 22),
          _titre('Activité récente'),
          const SizedBox(height: 10),
          _ligneStat('Publiées aujourd\'hui', '$jour', Icons.today_rounded,
              AppColors.primaryGreen),
          _ligneStat('Publiées cette semaine', '$semaine',
              Icons.date_range_rounded, AppColors.primaryGreen),
          _ligneStat('Total des annonces', '${ads.length}',
              Icons.list_alt_rounded, AppColors.textSecondary),
          const SizedBox(height: 22),
          _titre('Portefeuille'),
          const SizedBox(height: 10),
          _ligneStat(
            'Recharges à vérifier',
            '$_topUpsPending',
            Icons.notifications_active_rounded,
            _topUpsPending > 0
                ? AppColors.accentOrange
                : AppColors.textSecondary,
          ),
          _ligneStat('Total crédité aux membres', _money(_topUpsCredited),
              Icons.account_balance_wallet_rounded, AppColors.primaryGreen),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 22),
            _titre('Catégories les plus actives'),
            const SizedBox(height: 10),
            ...categories.take(6).map(
                  (e) => _barre(e.key, e.value, categories.first.value),
                ),
          ],
          if (villes.isNotEmpty) ...[
            const SizedBox(height: 22),
            _titre('Villes les plus actives'),
            const SizedBox(height: 10),
            ...villes.take(6).map(
                  (e) => _barre(e.key, e.value, villes.first.value),
                ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  static String _money(double v) =>
      v % 1 == 0 ? '${v.toInt()} \$' : '${v.toStringAsFixed(2)} \$';

  Widget _titre(String t) => Text(
        t,
        style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary),
      );

  Widget _kpi(String label, String valeur, IconData icon, Color couleur) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: couleur.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: couleur, size: 20),
          const SizedBox(height: 10),
          Text(valeur,
              style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: couleur,
                  height: 1.1)),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
        ],
      ),
    );
  }

  Widget _ligneStat(String label, String valeur, IconData icon, Color couleur) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: couleur),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13.5, color: AppColors.textSecondary)),
          ),
          Text(valeur,
              style: TextStyle(
                  fontSize: 15.5, fontWeight: FontWeight.w900, color: couleur)),
        ],
      ),
    );
  }

  /// Barre de proportion : comparer d'un coup d'œil vaut mieux
  /// qu'aligner des nombres bruts.
  Widget _barre(String label, int valeur, int maximum) {
    final ratio = maximum == 0 ? 0.0 : valeur / maximum;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis),
              ),
              Text('$valeur',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryGreen)),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: AppColors.divider,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.primaryGreen),
            ),
          ),
        ],
      ),
    );
  }
}
