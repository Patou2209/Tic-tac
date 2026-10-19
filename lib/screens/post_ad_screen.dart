import 'package:flutter/material.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Écran de publication d'annonce.
/// Le numéro WhatsApp du profil est utilisé comme contact vendeur.
class PostAdScreen extends StatefulWidget {
  const PostAdScreen({super.key});

  @override
  State<PostAdScreen> createState() => _PostAdScreenState();
}

class _PostAdScreenState extends State<PostAdScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _photoCtrl = TextEditingController();

  String? _category;
  String _city = kDefaultCity;
  String _priceType = 'fixed'; // fixed | negotiable | free
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _photoCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final priceTxt = _priceCtrl.text.trim().replaceAll(RegExp(r'[^\d]'), '');

    if (title.length < 5) {
      setState(() => _error = 'Titre trop court (5 caractères minimum).');
      return;
    }
    if (_category == null) {
      setState(() => _error = 'Veuillez choisir une catégorie.');
      return;
    }
    if (desc.length < 10) {
      setState(() => _error = 'Description trop courte (10 caractères min).');
      return;
    }
    if (_priceType == 'fixed' && priceTxt.isEmpty) {
      setState(() => _error = 'Veuillez indiquer un prix.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    // Récupérer le profil pour nom + téléphone WhatsApp
    final user = AuthService.instance.currentUser;
    final profile = await AuthService.instance.fetchProfile();
    final sellerName = (profile?['name'] as String?) ??
        user?.displayName ??
        'Vendeur Tic-Tac';
    final sellerPhone = (profile?['phone'] as String?) ?? '';

    final photoUrl = _photoCtrl.text.trim();
    final err = await AdsService.instance.publishAd(
      title: title,
      description: desc,
      price: _priceType == 'fixed' ? double.tryParse(priceTxt) : null,
      isNegotiable: _priceType == 'negotiable',
      isFree: _priceType == 'free',
      category: _category!,
      location: 'RD Congo, $_city'.replaceFirst('RD Congo, ', '') == _city
          ? _city
          : _city,
      sellerName: sellerName,
      sellerPhone: sellerPhone,
      userId: user?.uid ?? '',
      photos: photoUrl.isNotEmpty ? [photoUrl] : [],
    );

    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop(true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🎉 Votre annonce est publiée !'),
        backgroundColor: AppColors.primaryGreen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text('Publier une annonce',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _label('Titre de l\'annonce *'),
              TextField(
                controller: _titleCtrl,
                maxLength: 70,
                decoration: _dec('Ex: iPhone 13 Pro 256GB état neuf'),
              ),
              const SizedBox(height: 10),

              _label('Catégorie *'),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: _dec('Choisir une catégorie'),
                items: sampleCategories
                    .map((c) => DropdownMenuItem(
                        value: c.name,
                        child: Row(children: [
                          Icon(c.icon,
                              size: 18, color: Color(c.colorValue)),
                          const SizedBox(width: 10),
                          Text(c.name,
                              style: const TextStyle(fontSize: 14)),
                        ])))
                    .toList(),
                onChanged: (v) => setState(() => _category = v),
              ),
              const SizedBox(height: 16),

              _label('Ville *'),
              DropdownButtonFormField<String>(
                initialValue: _city,
                decoration: _dec(''),
                items: rdcCities
                    .map((v) => DropdownMenuItem(
                        value: v,
                        child:
                            Text(v, style: const TextStyle(fontSize: 14))))
                    .toList(),
                onChanged: (v) => setState(() => _city = v ?? kDefaultCity),
              ),
              const SizedBox(height: 16),

              _label('Prix'),
              Row(children: [
                _priceChip('fixed', 'Prix fixe'),
                const SizedBox(width: 8),
                _priceChip('negotiable', 'À négocier'),
                const SizedBox(width: 8),
                _priceChip('free', 'Gratuit'),
              ]),
              if (_priceType == 'fixed') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _dec('Montant en Francs Congolais (FC)')
                      .copyWith(suffixText: 'FC'),
                ),
              ],
              const SizedBox(height: 16),

              _label('Description *'),
              TextField(
                controller: _descCtrl,
                maxLines: 5,
                maxLength: 1000,
                decoration: _dec(
                    'Décrivez votre article : état, caractéristiques, raison de la vente…'),
              ),
              const SizedBox(height: 10),

              _label('Photo (URL — optionnel)'),
              TextField(
                controller: _photoCtrl,
                keyboardType: TextInputType.url,
                decoration: _dec('https://exemple.com/photo.jpg'),
              ),
              const SizedBox(height: 6),
              const Text(
                '📷 L\'upload de photos depuis la galerie arrive bientôt.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textLight),
              ),
              const SizedBox(height: 18),

              // Info contact
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(children: [
                  Icon(Icons.info_outline_rounded,
                      size: 18, color: AppColors.primaryGreen),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Les acheteurs vous contacteront sur le numéro WhatsApp de votre profil.',
                      style: TextStyle(
                          fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 16),

              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 17, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(_error!,
                            style: const TextStyle(
                                fontSize: 12.5, color: Colors.red))),
                  ]),
                ),

              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : _submit,
                  icon: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.2, color: Colors.white))
                      : const Icon(Icons.publish_rounded, size: 20),
                  label: Text(_busy ? 'Publication…' : 'Publier l\'annonce',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentOrange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String txt) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(txt,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary)),
      );

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle:
            const TextStyle(fontSize: 13.5, color: AppColors.textLight),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.divider)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.divider)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: AppColors.primaryGreen, width: 1.8)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      );

  Widget _priceChip(String value, String label) {
    final selected = _priceType == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _priceType = value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryGreen
                : AppColors.primaryGreen.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: selected
                    ? AppColors.primaryGreen
                    : AppColors.divider),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color:
                      selected ? Colors.white : AppColors.textSecondary)),
        ),
      ),
    );
  }
}
