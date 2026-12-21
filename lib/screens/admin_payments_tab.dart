import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../theme/app_theme.dart';

/// Onglet « Paiements » du tableau de bord administrateur.
///
/// Liste les annonces dont le paiement a été déclaré par l'annonceur et
/// attend une vérification. L'administrateur compare la référence avec le
/// relevé Mobile Money, puis valide (l'annonce passe en ligne) ou refuse
/// (l'annonce retourne en attente de paiement).
class AdminPaymentsTab extends StatefulWidget {
  /// Prévient le tableau de bord qu'un paiement a changé d'état,
  /// afin de rafraîchir les compteurs.
  final VoidCallback? onChanged;

  const AdminPaymentsTab({super.key, this.onChanged});

  @override
  State<AdminPaymentsTab> createState() => _AdminPaymentsTabState();
}

class _AdminPaymentsTabState extends State<AdminPaymentsTab> {
  List<AdModel> _all = [];
  bool _loading = true;
  String? _error;
  String _filter = 'reviewing';
  String? _workingId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // On réutilise le service : cache partagé et mapping unique.
      final all = await AdsService.instance.fetchAll(forceRefresh: true);
      final ads = all
          .where((a) =>
              a.paymentStatus == AdPayment.reviewing ||
              a.paymentStatus == AdPayment.pending)
          .toList();
      ads.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!mounted) return;
      setState(() {
        _all = ads;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger les paiements. Réessayez.';
        _loading = false;
      });
    }
  }

  List<AdModel> get _reviewing =>
      _all.where((a) => a.paymentStatus == AdPayment.reviewing).toList();

  List<AdModel> get _pending =>
      _all.where((a) => a.paymentStatus == AdPayment.pending).toList();

  List<AdModel> get _shown =>
      _filter == 'reviewing' ? _reviewing : _pending;

  void _snack(String msg, bool ok) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: ok ? AppColors.primaryGreen : Colors.red,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _approve(AdModel ad) async {
    setState(() => _workingId = ad.id);
    final err = await AdsService.instance.approvePayment(ad.id);
    if (!mounted) return;
    setState(() => _workingId = null);
    _snack(err ?? 'Paiement validé — l\'annonce est en ligne et '
        'l\'annonceur a été notifié.', err == null);
    if (err == null) {
      await _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _reject(AdModel ad) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Refuser ce paiement ?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'L\'annonce « ${ad.title} » retournera en attente de paiement '
              'et l\'annonceur sera notifié.',
              style: const TextStyle(fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: reasonCtrl,
              maxLength: 90,
              decoration: InputDecoration(
                labelText: 'Motif (facultatif)',
                hintText: 'Ex : référence introuvable',
                hintStyle: const TextStyle(fontSize: 12.5),
                isDense: true,
                counterText: '',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Refuser'),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true) return;
    setState(() => _workingId = ad.id);
    final err =
        await AdsService.instance.rejectPayment(ad.id, reason: reason);
    if (!mounted) return;
    setState(() => _workingId = null);
    _snack(err ?? 'Paiement refusé — l\'annonceur a été notifié.',
        err == null);
    if (err == null) {
      await _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _whatsapp(AdModel ad) async {
    final digits = ad.sellerPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      _snack('Numéro du vendeur indisponible.', false);
      return;
    }
    final msg = Uri.encodeComponent(
        'Bonjour ${ad.sellerName}, concernant votre annonce '
        '« ${ad.title} » sur Tic-Tac : ');
    final uri = Uri.parse('https://wa.me/$digits?text=$msg');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 44, color: AppColors.textLight),
              const SizedBox(height: 14),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Réessayer'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    foregroundColor: Colors.white),
              ),
            ],
          ),
        ),
      );
    }

    final list = _shown;
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primaryGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        children: [
          _filters(),
          const SizedBox(height: 14),
          if (list.isEmpty)
            _empty()
          else
            ...list.map((a) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _card(a),
                )),
        ],
      ),
    );
  }

  Widget _filters() {
    return Row(
      children: [
        Expanded(
          child: _filterCard(
            'À valider',
            _reviewing.length,
            Icons.notifications_active_rounded,
            AppColors.accentOrange,
            'reviewing',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _filterCard(
            'En attente',
            _pending.length,
            Icons.hourglass_empty_rounded,
            Colors.blueGrey,
            'pending',
          ),
        ),
      ],
    );
  }

  Widget _filterCard(
      String label, int count, IconData icon, Color color, String id) {
    final selected = _filter == id;
    return InkWell(
      onTap: () => setState(() => _filter = id),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: selected ? color : AppColors.divider,
              width: selected ? 1.6 : 1),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 21),
            const SizedBox(height: 5),
            Text('$count',
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w800, color: color)),
            Text(label,
                style: const TextStyle(
                    fontSize: 11, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _empty() {
    final waiting = _filter == 'reviewing';
    return Padding(
      padding: const EdgeInsets.only(top: 50),
      child: Column(
        children: [
          Icon(
              waiting
                  ? Icons.task_alt_rounded
                  : Icons.hourglass_disabled_rounded,
              size: 52,
              color: AppColors.textLight),
          const SizedBox(height: 14),
          Text(
            waiting
                ? 'Aucun paiement à valider.\nTout est à jour !'
                : 'Aucune annonce en attente de paiement.',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 13.5, color: AppColors.textSecondary, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _card(AdModel ad) {
    final reviewing = ad.paymentStatus == AdPayment.reviewing;
    final busy = _workingId == ad.id;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: reviewing
                ? AppColors.accentOrange.withValues(alpha: 0.5)
                : AppColors.divider,
            width: reviewing ? 1.4 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: ad.imageUrl.startsWith('http')
                        ? Image.network(ad.imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _thumbFallback())
                        : _thumbFallback(),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ad.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text('${ad.sellerName} · ${ad.location}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: reviewing
                        ? AppColors.accentOrange
                        : Colors.blueGrey,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(reviewing ? 'À VALIDER' : 'IMPAYÉE',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          if (reviewing) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                children: [
                  _row(Icons.account_balance_wallet_outlined, 'Opérateur',
                      _methodLabel(ad.paymentMethod)),
                  _row(Icons.phone_android_rounded, 'Payé depuis',
                      ad.paymentPayerNumber.isEmpty
                          ? '—'
                          : ad.paymentPayerNumber),
                  _row(Icons.receipt_long_rounded, 'Référence',
                      ad.paymentReference.isEmpty
                          ? '—'
                          : ad.paymentReference,
                      highlight: true),
                ],
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Contacter le vendeur',
                  onPressed: busy ? null : () => _whatsapp(ad),
                  icon: const Icon(Icons.chat_rounded,
                      color: Color(0xFF25D366), size: 21),
                ),
                const Spacer(),
                if (reviewing) ...[
                  TextButton(
                    onPressed: busy ? null : () => _reject(ad),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('Refuser',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    onPressed: busy ? null : () => _approve(ad),
                    icon: busy
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_rounded, size: 17),
                    label: const Text('Valider',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 9),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9)),
                    ),
                  ),
                ] else
                  const Text('En attente du paiement de l\'annonceur',
                      style: TextStyle(
                          fontSize: 11.5, color: AppColors.textLight)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _thumbFallback() => Container(
        color: const Color(0xFFEFF3F0),
        child: const Icon(Icons.image_outlined,
            size: 22, color: AppColors.textLight),
      );

  Widget _row(IconData icon, String label, String value,
      {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.textLight),
          const SizedBox(width: 8),
          Text(label,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
          const Spacer(),
          Flexible(
            child: Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: highlight ? 13 : 12.5,
                    fontWeight:
                        highlight ? FontWeight.w800 : FontWeight.w600,
                    color: highlight
                        ? AppColors.primaryGreen
                        : AppColors.textPrimary)),
          ),
        ],
      ),
    );
  }

  static String _methodLabel(String m) {
    switch (m) {
      case 'mpesa':
        return 'M-Pesa';
      case 'orange':
        return 'Orange Money';
      case 'airtel':
        return 'Airtel Money';
      default:
        return m.isEmpty ? '—' : m;
    }
  }
}
