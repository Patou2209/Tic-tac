import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/settings_service.dart';
import '../services/wallet_service.dart';
import '../theme/app_theme.dart';

/// Recharge du portefeuille Tic-Tac.
///
/// L'utilisateur choisit un pack, règle par Mobile Money puis déclare sa
/// référence de transaction. L'administrateur valide et le solde est
/// crédité : les annonces suivantes sont alors payées en un geste, sans
/// repasser par Mobile Money à chaque publication.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final _payerCtrl = TextEditingController();
  final _refCtrl = TextEditingController();

  AppSettings? _settings;
  double _balance = 0;
  List<TopUpRequest> _history = [];
  TopUpPackConfig? _pack;
  String _method = '';
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _payerCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = await SettingsService.instance.fetch();
    final b = await WalletService.instance.balance();
    final h = await WalletService.instance.myTopUps();
    if (!mounted) return;
    setState(() {
      _settings = s;
      _balance = b;
      _history = h;
      _loading = false;
    });
  }

  Future<void> _copy(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copié : $value'),
        backgroundColor: AppColors.primaryGreen,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _dial(String number) async {
    final uri = Uri.parse('tel:${Uri.encodeComponent(number)}');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) _copy(number, 'Numéro');
    }
  }

  Future<void> _submit() async {
    final pack = _pack;
    if (pack == null) {
      setState(() => _error = 'Choisissez d\'abord un montant de recharge.');
      return;
    }
    if (_method.isEmpty) {
      setState(() => _error = 'Indiquez par quel opérateur vous avez payé.');
      return;
    }
    final payer = _payerCtrl.text.trim();
    final ref = _refCtrl.text.trim();
    if (payer.length < 9) {
      setState(() => _error = 'Saisissez le numéro ayant servi au paiement.');
      return;
    }
    if (ref.length < 4) {
      setState(() =>
          _error = 'Saisissez la référence reçue par SMS après le paiement.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final id = await WalletService.instance.createTopUp(pack);
    if (id == null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Impossible de créer la demande. Réessayez.';
      });
      return;
    }
    final err = await WalletService.instance.declarePayment(
      topUpId: id,
      method: _method,
      payerNumber: payer,
      reference: ref,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }

    _payerCtrl.clear();
    _refCtrl.clear();
    setState(() {
      _pack = null;
      _method = '';
    });
    await _load();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.check_circle_rounded, color: AppColors.primaryGreen),
          SizedBox(width: 10),
          Expanded(child: Text('Déclaration reçue')),
        ]),
        content: const Text(
          'Votre recharge est en cours de vérification par notre équipe. '
          'Dès validation, le montant sera ajouté à votre solde et vous '
          'recevrez une notification.',
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Recharger mon compte',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _balanceCard(),
                  const SizedBox(height: 18),
                  _sectionTitle('1. Choisissez un montant'),
                  const SizedBox(height: 10),
                  _packsGrid(),
                  const SizedBox(height: 22),
                  _sectionTitle('2. Payez par Mobile Money'),
                  const SizedBox(height: 10),
                  _operators(),
                  const SizedBox(height: 22),
                  _sectionTitle('3. Déclarez votre paiement'),
                  const SizedBox(height: 10),
                  _form(),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    _errorBox(_error!),
                  ],
                  const SizedBox(height: 18),
                  _submitButton(),
                  if (_history.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    _sectionTitle('Mes recharges'),
                    const SizedBox(height: 10),
                    ..._history.take(8).map(_historyTile),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _sectionTitle(String t) => Text(
        t,
        style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary),
      );

  Widget _balanceCard() {
    final prix = _settings?.adPriceUsd ?? 2;
    final annonces = prix <= 0 ? 0 : (_balance / prix).floor();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryGreen, Color(0xFF074A1C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.account_balance_wallet_outlined,
                color: Colors.white70, size: 18),
            const SizedBox(width: 8),
            Text('Solde disponible',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 8),
          Text(
            '${_balance.toStringAsFixed(_balance % 1 == 0 ? 0 : 2)} \$',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w900,
                height: 1.1),
          ),
          const SizedBox(height: 6),
          Text(
            annonces > 0
                ? 'Soit $annonces annonce${annonces > 1 ? 's' : ''} '
                    'à ${prix % 1 == 0 ? prix.toInt() : prix} \$ pièce.'
                : 'Rechargez pour publier sans refaire un paiement '
                    'à chaque annonce.',
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 12.5,
                height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _packsGrid() {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.15,
      children: (_settings?.topUpPacks ?? kDefaultTopUpPacks).map((p) {
        final sel = _pack?.amount == p.amount;
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() {
            _pack = p;
            _error = null;
          }),
          child: Container(
            decoration: BoxDecoration(
              color: sel
                  ? AppColors.primaryGreen.withValues(alpha: 0.08)
                  : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: sel ? AppColors.primaryGreen : AppColors.divider,
                width: sel ? 1.8 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  p.label,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color:
                        sel ? AppColors.primaryGreen : AppColors.textPrimary,
                  ),
                ),
                if (p.bonus > 0) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.accentOrange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      p.bonusLabel,
                      style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accentOrange),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _operators() {
    final s = _settings;
    final ops = <_Op>[
      if ((s?.mpesaNumber ?? '').isNotEmpty)
        _Op('M-Pesa', s!.mpesaNumber, const Color(0xFFD32F2F)),
      if ((s?.orangeNumber ?? '').isNotEmpty)
        _Op('Orange Money', s!.orangeNumber, const Color(0xFFF57C00)),
      if ((s?.airtelNumber ?? '').isNotEmpty)
        _Op('Airtel Money', s!.airtelNumber, const Color(0xFFC62828)),
    ];
    if (ops.isEmpty) {
      return _infoBox(
        'Les numéros de paiement ne sont pas encore configurés. '
        'Contactez l\'équipe Tic-Tac.',
      );
    }
    return Column(
      children: ops.map((o) {
        final sel = _method == o.name;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: sel ? AppColors.primaryGreen : AppColors.divider,
              width: sel ? 1.8 : 1,
            ),
          ),
          child: ListTile(
            onTap: () => setState(() {
              _method = o.name;
              _error = null;
            }),
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                  color: o.color.withValues(alpha: 0.12),
                  shape: BoxShape.circle),
              child: Icon(Icons.smartphone_rounded, color: o.color, size: 19),
            ),
            title: Text(o.name,
                style: const TextStyle(
                    fontSize: 14.5, fontWeight: FontWeight.w700)),
            subtitle: Text(o.number,
                style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Copier le numéro',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () => _copy(o.number, o.name),
                ),
                IconButton(
                  tooltip: 'Composer',
                  icon: const Icon(Icons.call_rounded,
                      size: 18, color: AppColors.primaryGreen),
                  onPressed: () => _dial(o.number),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _form() {
    InputDecoration dec(String hint, IconData icon) => InputDecoration(
          hintText: hint,
          prefixIcon: Icon(icon, size: 19),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
        );
    return Column(
      children: [
        TextField(
          controller: _payerCtrl,
          keyboardType: TextInputType.phone,
          decoration: dec('Numéro ayant payé (ex. 0812345678)',
              Icons.phone_android_rounded),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _refCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration:
              dec('Référence de la transaction', Icons.receipt_long_rounded),
        ),
      ],
    );
  }

  Widget _submitButton() => SizedBox(
        height: 52,
        child: ElevatedButton.icon(
          onPressed: _busy ? null : _submit,
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.verified_outlined, size: 19),
          label: Text(_busy ? 'Envoi…' : 'Déclarer ma recharge'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentOrange,
            foregroundColor: Colors.white,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle:
                const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
        ),
      );

  Widget _historyTile(TopUpRequest t) {
    final (label, color) = switch (t.status) {
      TopUpStatus.approved => ('Créditée', AppColors.primaryGreen),
      TopUpStatus.reviewing => ('En vérification', AppColors.accentOrange),
      TopUpStatus.rejected => ('Refusée', Colors.redAccent),
      _ => ('En attente', AppColors.textLight),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t.creditedUsd.toStringAsFixed(t.creditedUsd % 1 == 0 ? 0 : 2)} \$',
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
                if (t.reference.isNotEmpty)
                  Text('Réf. ${t.reference}',
                      style: const TextStyle(
                          fontSize: 11.5, color: AppColors.textLight)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color)),
          ),
        ],
      ),
    );
  }

  Widget _infoBox(String msg) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.accentOrange.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: AppColors.accentOrange.withValues(alpha: 0.3)),
        ),
        child: Text(msg,
            style: const TextStyle(
                fontSize: 13, color: AppColors.textSecondary, height: 1.45)),
      );

  Widget _errorBox(String msg) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          const Icon(Icons.error_outline_rounded,
              color: Colors.redAccent, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(msg,
                style: const TextStyle(
                    fontSize: 13, color: Colors.redAccent, height: 1.4)),
          ),
        ]),
      );
}

class _Op {
  final String name;
  final String number;
  final Color color;
  const _Op(this.name, this.number, this.color);
}
