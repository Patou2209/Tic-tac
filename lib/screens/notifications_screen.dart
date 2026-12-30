import 'package:flutter/material.dart';

import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../services/notifications_service.dart';
import '../theme/app_theme.dart';
import 'detail_screen.dart';

/// Boîte de réception de l'utilisateur : décisions prises sur ses
/// annonces (paiement confirmé, paiement non confirmé) et informations
/// de l'équipe Tic-Tac.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = [];
  bool _loading = true;

  /// Identifiant de la notification en cours d'ouverture.
  String? _opening;

  /// Notifications non lues à l'ouverture : mises en évidence.
  Set<String> _nouvelles = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await NotificationsService.instance.fetch();
    if (!mounted) return;
    setState(() {
      _items = list;
      // Les non-lues restent mises en évidence pendant la consultation :
      // l'utilisateur voit d'un coup d'œil ce qui est nouveau.
      _nouvelles = list.where((n) => !n.read).map((n) => n.id).toSet();
      _loading = false;
    });
    // Consultées : on efface la pastille.
    await NotificationsService.instance.markAllRead();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Notifications',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? _empty()
              : RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.primaryGreen,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(14),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _dismissible(_items[i]),
                  ),
                ),
    );
  }

  Widget _empty() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          const Icon(Icons.notifications_none_rounded,
              size: 56, color: AppColors.textLight),
          const SizedBox(height: 16),
          const Text('Aucune notification pour le moment',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 44),
            child: Text(
              'Vous serez informé ici dès qu\'une décision concerne '
              'l\'une de vos annonces.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13, color: AppColors.textLight, height: 1.45),
            ),
          ),
        ],
      );

  /// Permet de supprimer la notification par glissement latéral.
  Widget _dismissible(AppNotification n) => Dismissible(
        key: ValueKey(n.id),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: Colors.redAccent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.delete_outline_rounded,
              color: Colors.redAccent),
        ),
        onDismissed: (_) => _delete(n),
        child: _tile(n),
      );

  Future<void> _delete(AppNotification n) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _items = _items.where((e) => e.id != n.id).toList();
      _nouvelles.remove(n.id);
    });
    final err = await NotificationsService.instance.delete(n.id);
    if (!mounted) return;
    if (err != null) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
      _load();
    } else {
      messenger.showSnackBar(
        const SnackBar(content: Text('Notification supprimée.')),
      );
    }
  }

  /// Ouvre l'annonce concernée par la notification.
  Future<void> _openAd(AppNotification n) async {
    if (n.adId.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _opening = n.id);
    AdModel? ad;
    try {
      ad = await AdsService.instance.fetchById(n.adId);
    } catch (_) {
      ad = null;
    }
    if (!mounted) return;
    setState(() => _opening = null);
    if (ad == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Cette annonce n\'est plus disponible.')),
      );
      return;
    }
    await navigator.push(
      MaterialPageRoute(builder: (_) => DetailScreen(ad: ad!)),
    );
  }

  Widget _tile(AppNotification n) {
    final (color, icon) = switch (n.type) {
      'payment_approved' => (AppColors.primaryGreen, Icons.verified_rounded),
      'payment_rejected' => (AppColors.accentOrange, Icons.info_rounded),
      _ => (Colors.blueGrey, Icons.campaign_rounded),
    };
    final cliquable = n.adId.isNotEmpty;
    final nouvelle = _nouvelles.contains(n.id);
    final contenu = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: nouvelle ? color.withValues(alpha: 0.05) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: nouvelle ? color.withValues(alpha: 0.55) : AppColors.divider,
            width: nouvelle ? 1.6 : 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.11),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(n.title,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w800)),
                    ),
                    if (nouvelle)
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text('NOUVEAU',
                            style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 0.4)),
                      ),
                    Text(n.timeAgo,
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textLight)),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _delete(n),
                      child: const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: Icon(Icons.close_rounded,
                            size: 16, color: AppColors.textLight),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(n.body,
                    style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: AppColors.textSecondary)),
                if (cliquable) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    if (_opening == n.id)
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(Icons.open_in_new_rounded, size: 14, color: color),
                    const SizedBox(width: 6),
                    Text(
                      _opening == n.id ? 'Ouverture…' : 'Voir l\'annonce',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: color),
                    ),
                  ]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    if (!cliquable) return contenu;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _opening == null ? () => _openAd(n) : null,
        child: contenu,
      ),
    );
  }
}
