import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/ads_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';

/// Écran de paiement d'une annonce.
///
/// Parcours : l'utilisateur a épuisé ses annonces gratuites. Son annonce
/// est enregistrée en « en attente de paiement ». Il envoie le montant au
/// numéro Mobile Money configuré par l'admin, saisit la référence de la
/// transaction, puis l'annonce passe « en validation ». L'administrateur
/// confirme depuis son tableau de bord et l'annonce est mise en ligne.
class PaymentScreen extends StatefulWidget {
  /// Identifiant de l'annonce à payer.
  final String adId;

  /// Titre de l'annonce, rappelé à l'utilisateur.
  final String adTitle;

  const PaymentScreen({super.key, required this.adId, required this.adTitle});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final TextEditingController _refCtrl = TextEditingController();
  final TextEditingController _payerCtrl = TextEditingController();

  AppSettings? _settings;
  String? _method;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _payerCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await SettingsService.instance.fetch();
      if (!mounted) return;
      setState(() {
        _settings = s;
        _method = _available(s).isNotEmpty ? _available(s).first.id : null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger les informations de paiement.';
        _loading = false;
      });
    }
  }

  /// Opérateurs Mobile Money renseignés par l'administrateur.
  List<_Operator> _available(AppSettings s) => [
        if (s.mpesaNumber.trim().isNotEmpty)
          _Operator('mpesa', 'M-Pesa', s.mpesaNumber.trim(),
              const Color(0xFFE11B22), 'assets/images/mpesa.png'),
        if (s.orangeNumber.trim().isNotEmpty)
          _Operator('orange', 'Orange Money', s.orangeNumber.trim(),
              const Color(0xFFFF7900), 'assets/images/orange_money.png'),
        if (s.airtelNumber.trim().isNotEmpty)
          _Operator('airtel', 'Airtel Money', s.airtelNumber.trim(),
              const Color(0xFFE4002B), 'assets/images/airtel_money.png'),
      ];

  String get _amount {
    final s = _settings;
    if (s == null) return '';
    final fc = s.adPriceFc;
    final usd = s.adPriceUsd;
    final parts = <String>[];
    if (fc > 0) parts.add('${_fmt(fc)} FC');
    if (usd > 0) parts.add('${_fmt(usd)} \$');
    return parts.join('  ·  ');
  }

  static String _fmt(double v) {
    final i = v.round();
    final s = i.toString();
    final b = StringBuffer();
    for (var k = 0; k < s.length; k++) {
      if (k > 0 && (s.length - k) % 3 == 0) b.write('.');
      b.write(s[k]);
    }
    return b.toString();
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Numéro $value copié'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primaryGreen,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _dial(String number) async {
    final uri = Uri.parse('tel:${number.replaceAll(' ', '')}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _submit() async {
    final ref = _refCtrl.text.trim();
    final payer = _payerCtrl.text.trim();
    if (_method == null) {
      setState(() => _error = 'Choisissez un mode de paiement.');
      return;
    }
    if (payer.replaceAll(RegExp(r'\D'), '').length < 9) {
      setState(() => _error = 'Entrez le numéro depuis lequel vous avez payé.');
      return;
    }
    if (ref.length < 4) {
      setState(() => _error =
          'Entrez la référence de la transaction reçue par SMS (4 caractères minimum).');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final err = await AdsService.instance.declarePayment(
      adId: widget.adId,
      method: _method!,
      payerNumber: payer,
      reference: ref,
    );

    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    setState(() => _busy = false);
    await _showSuccess();
  }

  Future<void> _showSuccess() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: AppColors.primaryGreen.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.mark_email_read_rounded,
                  color: AppColors.primaryGreen, size: 32),
            ),
            const SizedBox(height: 16),
            const Text('Paiement déclaré',
                style:
                    TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            const Text(
              'Merci ! Notre équipe vérifie votre paiement. '
              'Votre annonce sera mise en ligne dès validation, '
              'généralement sous quelques heures.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Compris',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Paiement de l\'annonce',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  _adRecap(),
                  const SizedBox(height: 18),
                  _steps(),
                  const SizedBox(height: 18),
                  _operators(),
                  const SizedBox(height: 18),
                  _form(),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    _errorBox(_error!),
                  ],
                  const SizedBox(height: 18),
                  _submitButton(),
                  const SizedBox(height: 14),
                  const Text(
                    'Votre annonce reste enregistrée. Vous pouvez revenir '
                    'la payer plus tard depuis « Mes annonces ».',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textLight, height: 1.4),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _adRecap() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryGreen, Color(0xFF085B24)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.campaign_rounded,
                  color: Colors.white, size: 19),
              const SizedBox(width: 7),
              Expanded(
                child: Text(widget.adTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Montant à payer',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5)),
          const SizedBox(height: 4),
          Text(_amount.isEmpty ? 'À confirmer' : _amount,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5)),
        ],
      ),
    );
  }

  Widget _steps() {
    const items = [
      ('1', 'Envoyez le montant au numéro ci-dessous'),
      ('2', 'Notez la référence reçue par SMS'),
      ('3', 'Saisissez-la ici et validez'),
      ('4', 'Nous vérifions et publions votre annonce'),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Comment ça marche',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          for (final (n, label) in items) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.primaryGreen.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Text(n,
                      style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryGreen)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(label,
                        style: const TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: AppColors.textSecondary)),
                  ),
                ),
              ],
            ),
            if (n != '4') const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _operators() {
    final ops = _settings == null ? <_Operator>[] : _available(_settings!);
    if (ops.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF4E5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFFD9A0)),
        ),
        child: const Row(
          children: [
            Icon(Icons.info_outline_rounded,
                color: Color(0xFFB26A00), size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Aucun numéro de paiement n\'est configuré pour le moment. '
                'Contactez l\'équipe Tic-Tac.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF8A5200)),
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Payez sur ce numéro',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        for (final op in ops) ...[
          _operatorCard(op),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _operatorCard(_Operator op) {
    final selected = _method == op.id;
    return InkWell(
      onTap: () => setState(() => _method = op.id),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? op.color : AppColors.divider,
              width: selected ? 1.8 : 1),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(op.asset,
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                        width: 40,
                        height: 40,
                        color: op.color.withValues(alpha: 0.12),
                        child: Icon(Icons.account_balance_wallet_rounded,
                            color: op.color, size: 20),
                      )),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(op.label,
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(op.number,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: AppColors.textPrimary)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copier le numéro',
              onPressed: () => _copy(op.number),
              icon: const Icon(Icons.copy_rounded,
                  size: 19, color: AppColors.textSecondary),
            ),
            IconButton(
              tooltip: 'Composer',
              onPressed: () => _dial(op.number),
              icon: Icon(Icons.phone_rounded, size: 19, color: op.color),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Confirmez votre paiement',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          const Text('Votre numéro de paiement',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          TextField(
            controller: _payerCtrl,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: _dec('Ex : 0812345678', Icons.phone_outlined),
          ),
          const SizedBox(height: 14),
          const Text('Référence de la transaction',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          TextField(
            controller: _refCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: _dec('Ex : CI250118.1432.A12345',
                Icons.receipt_long_outlined),
          ),
          const SizedBox(height: 8),
          const Text(
            'La référence figure dans le SMS de confirmation envoyé '
            'par votre opérateur après le transfert.',
            style: TextStyle(
                fontSize: 11.5, color: AppColors.textLight, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _submitButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _busy ? null : _submit,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryGreen,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.primaryGreen.withValues(alpha: .5),
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2.2, color: Colors.white))
            : const Text('J\'ai payé — envoyer pour validation',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
      ),
    );
  }

  Widget _errorBox(String msg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFDECEC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFF5C2C2)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded,
                color: Color(0xFFC62828), size: 19),
            const SizedBox(width: 9),
            Expanded(
              child: Text(msg,
                  style: const TextStyle(
                      fontSize: 12.5, color: Color(0xFFC62828), height: 1.35)),
            ),
          ],
        ),
      );

  static InputDecoration _dec(String hint, IconData icon) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: AppColors.textLight),
        prefixIcon: Icon(icon, size: 19, color: AppColors.textLight),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: AppColors.divider)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: AppColors.divider)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide:
                const BorderSide(color: AppColors.primaryGreen, width: 1.7)),
      );
}

class _Operator {
  final String id;
  final String label;
  final String number;
  final Color color;
  final String asset;
  const _Operator(this.id, this.label, this.number, this.color, this.asset);
}
