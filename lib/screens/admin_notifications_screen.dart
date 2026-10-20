import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/ads_service.dart';
import '../services/settings_service.dart';
import '../services/notifications_service.dart';
import '../theme/app_theme.dart';

/// Page Notifications (admin) : liste des paiements en attente de
/// validation, avec actions rapides Valider / Rejeter.
class AdminNotificationsScreen extends StatefulWidget {
  const AdminNotificationsScreen({super.key});

  @override
  State<AdminNotificationsScreen> createState() =>
      _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends State<AdminNotificationsScreen> {
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    NotificationsService.instance.addListener(_onChanged);
    // Ouvrir la page = marquer les notifications comme lues
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => NotificationsService.instance.markAllRead());
  }

  @override
  void dispose() {
    NotificationsService.instance.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pending = NotificationsService.instance.pending;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        title: const Text('Notifications',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: pending.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 130),
                  Icon(Icons.notifications_off_outlined,
                      size: 56, color: AppColors.textLight),
                  SizedBox(height: 12),
                  Center(
                      child: Text('Aucune notification.',
                          style:
                              TextStyle(color: AppColors.textSecondary))),
                  SizedBox(height: 6),
                  Center(
                      child: Text(
                          'Les paiements à valider apparaîtront ici.',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.textLight))),
                ],
              )
            : ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: pending.length,
                itemBuilder: (context, i) => _notifCard(pending[i]),
              ),
      ),
    );
  }

  Widget _notifCard(Map<String, dynamic> p) {
    final adId = p['id'] as String;
    final title = (p['title'] as String?) ?? 'Annonce';
    final seller = (p['seller_name'] as String?) ??
        (p['sellerName'] as String?) ??
        'Utilisateur';
    final methodId = (p['payment_method'] as String?) ?? 'mpesa';
    final method = PaymentMethod.byId(methodId);
    final payer = (p['payment_payer_number'] as String?) ?? '—';
    final ref = (p['payment_reference'] as String?) ?? '';
    final declared = p['payment_declared_at'];
    final when =
        declared is Timestamp ? _timeAgo(declared.toDate()) : '';
    final busy = _busy.contains(adId);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.badgeTopAd, width: 1.1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.accentOrange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.payments_rounded,
                    size: 20, color: AppColors.accentOrange),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Paiement à valider',
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.accentOrange)),
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              if (when.isNotEmpty)
                Text(when,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textLight)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _chip(Icons.person_outline_rounded, seller),
              _chip(Icons.phone_android_rounded, '${method.name} • $payer'),
              if (ref.isNotEmpty) _chip(Icons.tag_rounded, 'Réf : $ref'),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : () => _decide(adId, false),
                  icon: const Icon(Icons.close_rounded, size: 17),
                  label: const Text('Rejeter'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: busy ? null : () => _decide(adId, true),
                  icon: busy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_rounded, size: 17),
                  label: const Text('Valider'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.badgeOnline,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.textSecondary),
          const SizedBox(width: 4),
          Text(text,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
        ],
      );

  Future<void> _decide(String adId, bool approve) async {
    setState(() => _busy.add(adId));
    final err = approve
        ? await AdsService.instance.approvePayment(adId)
        : await AdsService.instance.rejectPayment(adId);
    if (!mounted) return;
    setState(() => _busy.remove(adId));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(err ??
          (approve
              ? 'Paiement validé — annonce en ligne !'
              : 'Paiement rejeté.')),
      backgroundColor: err == null
          ? (approve ? AppColors.primaryGreen : Colors.orange)
          : Colors.red,
    ));
    // La liste se met à jour toute seule (écoute temps réel)
  }

  String _timeAgo(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'à l\'instant';
    if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
    return 'il y a ${diff.inDays} j';
  }
}
