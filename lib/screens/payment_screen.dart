import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/ads_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';

/// Écran de paiement d'une annonce par Mobile Money.
/// L'utilisateur choisit l'opérateur, envoie l'argent au numéro affiché,
/// puis déclare son paiement (numéro utilisé + référence).
/// L'annonce passera en ligne après validation par l'admin.
class PaymentScreen extends StatefulWidget {
  final String adId;
  final String adTitle;
  const PaymentScreen({super.key, required this.adId, required this.adTitle});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  AppSettings? _settings;
  bool _loading = true;
  bool _busy = false;
  String _method = 'mpesa';
  final _payerCtrl = TextEditingController();
  final _refCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = await SettingsService.instance.fetch(forceRefresh: true);
    if (!mounted) return;
    setState(() {
      _settings = s;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _payerCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  String get _targetNumber =>
      SettingsService.instance.numberFor(_settings!, _method);

  Future<void> _submit() async {
    final payer = _payerCtrl.text.trim();
    if (payer.length < 9) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Indiquez le numéro avec lequel vous avez payé.')));
      return;
    }
    setState(() => _busy = true);
    final err = await AdsService.instance.declarePayment(
      adId: widget.adId,
      method: _method,
      payerNumber: payer,
      reference: _refCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(err), backgroundColor: Colors.red));
      return;
    }
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.hourglass_top_rounded, color: AppColors.badgeTopAd),
          SizedBox(width: 10),
          Expanded(child: Text('Paiement déclaré')),
        ]),
        content: const Text(
            'Votre paiement est en cours de validation par notre équipe. '
            'Votre annonce sera mise en ligne dès confirmation (généralement '
            'sous quelques heures).'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pop(true);
            },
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
        title: const Text('Paiement de l\'annonce',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Montant à payer
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          const Text('Montant à payer',
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 13)),
                          const SizedBox(height: 6),
                          Text(_settings!.priceDisplay,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text('Annonce : ${widget.adTitle}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    const Text('1. Choisissez votre opérateur',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Row(
                      children: PaymentMethod.all
                          .map((m) => Expanded(child: _methodCard(m)))
                          .toList(),
                    ),
                    const SizedBox(height: 22),

                    const Text('2. Envoyez le montant au numéro',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    _numberBox(),
                    const SizedBox(height: 22),

                    const Text('3. Déclarez votre paiement',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _payerCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: _dec(
                          'Numéro avec lequel vous avez payé *',
                          Icons.phone_android_rounded),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _refCtrl,
                      decoration: _dec(
                          'Référence de la transaction (optionnel)',
                          Icons.receipt_long_rounded),
                    ),
                    const SizedBox(height: 24),

                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _busy ? null : _submit,
                        icon: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check_circle_rounded),
                        label: Text(
                            _busy ? 'Envoi...' : 'J\'ai payé — Valider',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accentOrange,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded,
                              color: Colors.blue, size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Votre annonce sera mise en ligne après '
                              'validation du paiement par notre équipe.',
                              style:
                                  TextStyle(fontSize: 12.5, color: Colors.blue),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _methodCard(PaymentMethod m) {
    final selected = _method == m.id;
    return GestureDetector(
      onTap: () => setState(() => _method = m.id),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primaryGreen : AppColors.inputBorder,
            width: selected ? 2.2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                      color: AppColors.primaryGreen.withValues(alpha: 0.18),
                      blurRadius: 8,
                      offset: const Offset(0, 3))
                ]
              : null,
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(m.asset,
                  height: 42, width: 60, fit: BoxFit.contain),
            ),
            const SizedBox(height: 8),
            Text(m.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? AppColors.primaryGreen
                        : AppColors.textSecondary)),
            if (selected)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Icon(Icons.check_circle_rounded,
                    color: AppColors.primaryGreen, size: 16),
              ),
          ],
        ),
      ),
    );
  }

  Widget _numberBox() {
    final number = _targetNumber;
    final method = PaymentMethod.byId(_method);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.inputBorder),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(method.asset,
                height: 36, width: 50, fit: BoxFit.contain),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(method.name,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary)),
                Text(
                  number.isEmpty ? 'Numéro non configuré' : number,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: number.isEmpty
                          ? Colors.red
                          : AppColors.textPrimary),
                ),
              ],
            ),
          ),
          if (number.isNotEmpty)
            IconButton(
              tooltip: 'Copier le numéro',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: number));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Numéro copié !'),
                    duration: Duration(seconds: 1)));
              },
              icon: const Icon(Icons.copy_rounded,
                  color: AppColors.primaryGreen, size: 20),
            ),
        ],
      ),
    );
  }

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: AppColors.primaryGreen, width: 1.6),
        ),
      );
}
