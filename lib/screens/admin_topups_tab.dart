import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/wallet_service.dart';
import '../theme/app_theme.dart';

/// Onglet « Recharges » de l'espace administrateur.
///
/// Chaque utilisateur déclare son règlement Mobile Money ; l'administrateur
/// vérifie la référence auprès de l'opérateur puis crédite ou refuse.
class AdminTopUpsTab extends StatefulWidget {
  final VoidCallback? onChanged;
  const AdminTopUpsTab({super.key, this.onChanged});

  @override
  State<AdminTopUpsTab> createState() => _AdminTopUpsTabState();
}

class _AdminTopUpsTabState extends State<AdminTopUpsTab> {
  List<TopUpRequest> _items = [];

  /// Nom et téléphone des demandeurs, pour un contact direct.
  final Map<String, Map<String, String>> _users = {};

  bool _loading = true;
  String? _busyId;
  String? _error;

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
      final list = await WalletService.instance.pendingTopUps();
      // Un identifiant technique ne dit rien à l'administrateur :
      // on récupère le nom et le téléphone de chaque demandeur.
      for (final t in list) {
        if (t.userId.isEmpty || _users.containsKey(t.userId)) continue;
        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(t.userId)
              .get();
          final m = doc.data() ?? {};
          _users[t.userId] = {
            'name': (m['name'] as String?) ?? '',
            'phone': (m['phone'] as String?) ?? '',
          };
        } catch (_) {
          _users[t.userId] = {'name': '', 'phone': ''};
        }
      }
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger les recharges : $e';
        _loading = false;
      });
    }
  }

  Future<void> _approve(TopUpRequest t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Créditer cette recharge ?'),
        content: Text(
          'Le compte de ${_nameOf(t)} sera crédité de '
          '${_money(t.creditedUsd)}.\n\n'
          'Montant payé : ${_money(t.amountUsd)}\n'
          'Référence : ${t.reference}\n'
          'Numéro : ${t.payerNumber}\n\n'
          'Vérifiez la transaction auprès de l\'opérateur avant de valider.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Créditer'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busyId = t.id);
    final err = await WalletService.instance.approveTopUp(t.id);
    if (!mounted) return;
    setState(() => _busyId = null);
    _snack(err ?? 'Recharge créditée. L\'utilisateur a été informé.',
        error: err != null);
    if (err == null) {
      await _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _reject(TopUpRequest t) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Refuser cette recharge ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Aucun montant ne sera crédité à ${_nameOf(t)}.',
                style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'Motif (facultatif) : référence introuvable…',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Refuser'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busyId = t.id);
    final err = await WalletService.instance
        .rejectTopUp(t.id, reason: ctrl.text.trim());
    if (!mounted) return;
    setState(() => _busyId = null);
    _snack(err ?? 'Recharge refusée. L\'utilisateur a été informé.',
        error: err != null);
    if (err == null) {
      await _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _whatsapp(TopUpRequest t) async {
    final phone =
        (_users[t.userId]?['phone'] ?? '').replaceAll(RegExp(r'\D'), '');
    final target =
        phone.isNotEmpty ? phone : t.payerNumber.replaceAll(RegExp(r'\D'), '');
    if (target.isEmpty) {
      _snack('Aucun numéro disponible pour ce membre.', error: true);
      return;
    }
    final text = Uri.encodeComponent(
      'Bonjour, au sujet de votre recharge Tic-Tac de '
      '${_money(t.amountUsd)} (réf. ${t.reference}).',
    );
    try {
      await launchUrl(Uri.parse('https://wa.me/$target?text=$text'),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) _snack('Impossible d\'ouvrir WhatsApp.', error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? Colors.redAccent : AppColors.primaryGreen,
      ),
    );
  }

  String _nameOf(TopUpRequest t) {
    final n = _users[t.userId]?['name'] ?? '';
    return n.isEmpty ? 'ce membre' : n;
  }

  static String _money(double v) =>
      v % 1 == 0 ? '${v.toInt()} \$' : '${v.toStringAsFixed(2)} \$';

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  size: 46, color: Colors.redAccent),
              const SizedBox(height: 14),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              ElevatedButton(onPressed: _load, child: const Text('Réessayer')),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 120),
                Icon(Icons.account_balance_wallet_outlined,
                    size: 54, color: AppColors.textLight),
                SizedBox(height: 16),
                Text('Aucune recharge à vérifier',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary)),
                SizedBox(height: 8),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 44),
                  child: Text(
                    'Les demandes déclarées par les membres apparaîtront '
                    'ici, prêtes à être vérifiées puis créditées.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 13, color: AppColors.textLight, height: 1.45),
                  ),
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _tile(_items[i]),
            ),
    );
  }

  Widget _tile(TopUpRequest t) {
    final busy = _busyId == t.id;
    final nom = _users[t.userId]?['name'] ?? '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border:
            Border.all(color: AppColors.accentOrange.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.accentOrange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.account_balance_wallet_rounded,
                    color: AppColors.accentOrange, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _money(t.amountUsd),
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                    if (t.creditedUsd > t.amountUsd)
                      Text(
                        'à créditer : ${_money(t.creditedUsd)} '
                        '(bonus ${_money(t.creditedUsd - t.amountUsd)})',
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryGreen),
                      ),
                    Text(
                      nom.isEmpty ? 'Membre' : nom,
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accentOrange,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text('À VÉRIFIER',
                    style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.3)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _line(Icons.smartphone_rounded, 'Opérateur',
              t.method.isEmpty ? '—' : t.method),
          _line(Icons.phone_android_rounded, 'Numéro payeur',
              t.payerNumber.isEmpty ? '—' : t.payerNumber),
          _line(Icons.receipt_long_rounded, 'Référence',
              t.reference.isEmpty ? '—' : t.reference),
          const SizedBox(height: 14),
          // Boutons sur deux lignes : trois libelles cote a cote se
          // retrouvaient coupes en plusieurs morceaux sur petit ecran.
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: busy ? null : () => _approve(t),
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_rounded, size: 18),
              label: Text(
                  busy ? 'Traitement…' : 'Créditer ${_money(t.creditedUsd)}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                textStyle:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _whatsapp(t),
                    icon: const Icon(Icons.chat_outlined, size: 16),
                    label: const Text('Contacter'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF25D366),
                      side: const BorderSide(color: Color(0xFF25D366)),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      textStyle: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _reject(t),
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('Refuser'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      textStyle: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _line(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Icon(icon, size: 15, color: AppColors.textLight),
            const SizedBox(width: 8),
            Text('$label : ',
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.textLight)),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
}
