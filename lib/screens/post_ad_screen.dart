import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../services/auth_service.dart';
import '../services/storage_service.dart';
import '../services/quota_service.dart';
import '../services/settings_service.dart';
import '../services/wallet_service.dart';
import '../services/draft_service.dart';
import 'payment_screen.dart';
import '../theme/app_theme.dart';

/// Écran de publication / modification d'annonce.
/// Le numéro WhatsApp du profil est utilisé comme contact vendeur.
/// Si [editAd] est fourni, l'écran passe en mode édition.
class PostAdScreen extends StatefulWidget {
  final AdModel? editAd;
  const PostAdScreen({super.key, this.editAd});

  @override
  State<PostAdScreen> createState() => _PostAdScreenState();
}

class _PostAdScreenState extends State<PostAdScreen>
    with WidgetsBindingObserver {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();

  static const int kMaxPhotos = 3;
  static const int kMinPhotos = 1;

  final ImagePicker _picker = ImagePicker();
  final List<Uint8List> _photos = []; // photos sélectionnées (max 3)
  final List<String> _photoHashes = []; // empreintes SHA-256 (anti-doublon)

  /// URL déjà sur Storage, alignées sur [_photos] : une entrée non vide
  /// signale une photo inchangée qu'il est inutile de réenvoyer.
  final List<String> _existingPhotoUrls = [];

  /// Quota d'annonces gratuites (affiché avant publication).
  FreeAdsQuota? _quota;

  /// Prix d'une annonce payante, tel que configuré par l'administrateur.
  String? _prixAnnonce;

  static String _hash(Uint8List bytes) => sha256.convert(bytes).toString();

  String? _category;
  String _city = kDefaultCity;
  String _priceType = 'fixed'; // fixed | negotiable | free
  String _currency = 'FC'; // FC | USD
  String _condition = 'occasion'; // neuf | occasion (Vehicules)
  String _jobType = 'presentiel'; // presentiel | distance | hybride (Emploi)
  final _positionsCtrl = TextEditingController(text: '1');
  final _salaryMaxCtrl = TextEditingController();
  final _quantityCtrl = TextEditingController(text: '1');

  bool get _isVehicle => _category == 'Véhicules';
  bool get _isJob => _category == 'Emploi';

  /// Catégories "produits" avec État Neuf/Occasion + Quantité
  bool get _isProduct =>
      _category == 'Électronique' ||
      _category == 'Maison & Jardin' ||
      _category == 'Bureaux' ||
      _category == 'Électroménager' ||
      _category == 'Mode' ||
      _category == 'Sports & Loisirs' ||
      _category == 'Bébé & Enfant' ||
      _category == 'Autres';
  bool _busy = false;
  String? _error;

  /// Vrai dès que l'utilisateur a saisi quelque chose : sert à savoir
  /// s'il faut l'avertir avant de quitter et s'il faut garder un brouillon.
  bool _dirty = false;

  /// Empêche la sauvegarde du brouillon une fois l'annonce publiée.
  bool _published = false;

  bool get _isEdit => widget.editAd != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final ad = widget.editAd;
    if (ad != null) {
      _titleCtrl.text = ad.title;
      _descCtrl.text = ad.description;
      _currency = ad.currency;
      if (ad.isFree) {
        _priceType = 'free';
      } else if (ad.isNegotiable) {
        _priceType = 'negotiable';
      } else {
        _priceType = 'fixed';
        if (ad.price != null) {
          _priceCtrl.text = ad.price!.toInt().toString();
        }
      }
      if (sampleCategories.any((c) => c.name == ad.category)) {
        _category = ad.category;
      }
      if (rdcCities.contains(ad.location)) {
        _city = ad.location;
      }
      if (ad.condition.isNotEmpty) _condition = ad.condition;
      if (ad.jobType.isNotEmpty) _jobType = ad.jobType;
      _positionsCtrl.text = ad.positionsCount.toString();
      _quantityCtrl.text = ad.quantity.toString();
      if (ad.salaryMax != null) {
        _salaryMaxCtrl.text = ad.salaryMax!.toInt().toString();
      }
      // Recharger les photos existantes : URL Storage (nouveau format)
      // ou base64 (annonces antérieures à la migration).
      for (final p in ad.photos) {
        if (p.startsWith('http')) {
          _existingPhotoUrls.add(p);
          _photos.add(Uint8List(0)); // place réservée, non réenvoyée
          _photoHashes.add('');
        } else if (p.startsWith('data:image')) {
          try {
            final b64 = p.substring(p.indexOf(',') + 1);
            final bytes = base64Decode(b64);
            _existingPhotoUrls.add('');
            _photos.add(bytes);
            _photoHashes.add(_hash(bytes));
          } catch (_) {}
        }
      }
    } else {
      QuotaService.instance.status().then((q) {
        if (mounted) setState(() => _quota = q);
      }).catchError((_) {});
      SettingsService.instance.fetch().then((s) {
        if (!mounted) return;
        final usd = s.adPriceUsd;
        setState(() => _prixAnnonce = '${usd % 1 == 0 ? usd.toInt() : usd} \$');
      }).catchError((_) {});
      // Reprise d'une saisie interrompue (retour arrière, fermeture
      // de l'application, passage par Mobile Money...).
      WidgetsBinding.instance.addPostFrameCallback((_) => _offerDraft());
    }
    for (final c in [
      _titleCtrl,
      _descCtrl,
      _priceCtrl,
      _positionsCtrl,
      _salaryMaxCtrl,
      _quantityCtrl,
    ]) {
      c.addListener(_markDirty);
    }
  }

  void _markDirty() {
    if (!_dirty) _dirty = true;
  }

  // ── Brouillon : sauvegarde et reprise ─────────────────────────
  Map<String, dynamic> _draftFields() => {
        'title': _titleCtrl.text,
        'description': _descCtrl.text,
        'price': _priceCtrl.text,
        'category': _category,
        'city': _city,
        'priceType': _priceType,
        'currency': _currency,
        'condition': _condition,
        'jobType': _jobType,
        'positions': _positionsCtrl.text,
        'salaryMax': _salaryMaxCtrl.text,
        'quantity': _quantityCtrl.text,
      };

  /// Enregistrement demandé explicitement par l'utilisateur.
  Future<void> _saveDraftManually() async {
    final messenger = ScaffoldMessenger.of(context);
    await _saveDraft();
    if (!mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Brouillon enregistré. Vous le retrouverez '
            'à votre prochaine visite.'),
        backgroundColor: AppColors.primaryGreen,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _saveDraft() async {
    if (_isEdit || _published) return;
    await DraftService.instance.save(
      fields: _draftFields(),
      photos: _photos.where((b) => b.isNotEmpty).toList(),
    );
  }

  void _applyDraft(AdDraft d) {
    final f = d.fields;
    String str(String k) => (f[k] as String? ?? '');
    setState(() {
      _titleCtrl.text = str('title');
      _descCtrl.text = str('description');
      _priceCtrl.text = str('price');
      final cat = f['category'] as String?;
      if (cat != null && sampleCategories.any((c) => c.name == cat)) {
        _category = cat;
      }
      final city = f['city'] as String?;
      if (city != null && rdcCities.contains(city)) _city = city;
      if (str('priceType').isNotEmpty) _priceType = str('priceType');
      if (str('currency').isNotEmpty) _currency = str('currency');
      if (str('condition').isNotEmpty) _condition = str('condition');
      if (str('jobType').isNotEmpty) _jobType = str('jobType');
      if (str('positions').isNotEmpty) _positionsCtrl.text = str('positions');
      if (str('salaryMax').isNotEmpty) _salaryMaxCtrl.text = str('salaryMax');
      if (str('quantity').isNotEmpty) _quantityCtrl.text = str('quantity');
      for (final bytes in d.photos.take(kMaxPhotos)) {
        _photos.add(bytes);
        _photoHashes.add(_hash(bytes));
        _existingPhotoUrls.add('');
      }
      _dirty = true;
    });
  }

  Future<void> _offerDraft() async {
    final draft = await DraftService.instance.load();
    if (draft == null || !mounted) return;
    final reprendre = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.history_rounded, color: AppColors.primaryGreen),
          SizedBox(width: 10),
          Expanded(child: Text('Reprendre votre annonce ?')),
        ]),
        content: Text(
          'Vous aviez commencé « ${draft.title} »'
          '${draft.photos.isNotEmpty ? ' avec ${draft.photos.length} photo'
              '${draft.photos.length > 1 ? 's' : ''}' : ''}. '
          'Souhaitez-vous continuer là où vous vous étiez arrêté ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Recommencer'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reprendre'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (reprendre == true) {
      _applyDraft(draft);
    } else {
      await DraftService.instance.clear();
    }
  }

  /// Interception du retour arrière : on ne perd jamais une saisie
  /// sans l'accord explicite de l'utilisateur.
  Future<void> _onPopInvoked(bool didPop, Object? result) async {
    if (didPop) return;
    final nav = Navigator.of(context);
    if (_isEdit || !_dirty || _published) {
      nav.pop();
      return;
    }
    final choix = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Quitter la publication ?'),
        content: const Text(
          'Votre annonce n\'est pas encore publiée. '
          'Nous pouvons la conserver pour que vous la retrouviez '
          'à votre prochaine visite.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'rester'),
              child: const Text('Continuer la saisie')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'supprimer'),
            child: const Text('Supprimer',
                style: TextStyle(color: Colors.redAccent)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, 'garder'),
            child: const Text('Conserver'),
          ),
        ],
      ),
    );
    if (choix == null || choix == 'rester') return;
    if (choix == 'garder') {
      await _saveDraft();
    } else {
      await DraftService.instance.clear();
    }
    if (mounted) nav.pop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // L'utilisateur bascule vers Mobile Money ou ferme l'application :
    // sa saisie est conservée sans qu'il ait à y penser.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (_dirty && !_isEdit && !_published) _saveDraft();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final c in [
      _titleCtrl,
      _descCtrl,
      _priceCtrl,
      _positionsCtrl,
      _salaryMaxCtrl,
      _quantityCtrl,
    ]) {
      c.removeListener(_markDirty);
    }
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _positionsCtrl.dispose();
    _salaryMaxCtrl.dispose();
    _quantityCtrl.dispose();
    super.dispose();
  }

  // ── Choix de la source : appareil photo ou galerie ────────────
  Future<void> _choosePhotoSource() async {
    if (kMaxPhotos - _photos.length <= 0) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text('Ajouter une photo',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text(
                'Une photo nette de l\'article attire bien plus d\'acheteurs.',
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primaryGreen.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.photo_camera_rounded,
                      color: AppColors.primaryGreen, size: 20),
                ),
                title: const Text('Prendre une photo',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                subtitle: const Text('Ouvre l\'appareil photo',
                    style: TextStyle(fontSize: 12.5)),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.accentOrange.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.photo_library_rounded,
                      color: AppColors.accentOrange, size: 20),
                ),
                title: const Text('Choisir dans la galerie',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                subtitle: const Text('Photos déjà enregistrées',
                    style: TextStyle(fontSize: 12.5)),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;
    if (source == ImageSource.camera) {
      await _takePhoto();
    } else {
      await _pickPhotos();
    }
  }

  /// Prise de vue directe depuis l'application.
  Future<void> _takePhoto() async {
    if (kMaxPhotos - _photos.length <= 0) return;
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 60,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!_acceptPhoto(bytes)) return;
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'Impossible d\'ouvrir l\'appareil photo. Vérifiez que '
                'l\'autorisation est accordée dans les réglages du téléphone.');
      }
    }
  }

  /// Ajoute une photo si elle n'est pas déjà présente et pas trop lourde.
  /// Renvoie `false` et prévient l'utilisateur si elle est écartée.
  bool _acceptPhoto(Uint8List bytes) {
    final hash = _hash(bytes);
    if (_photoHashes.contains(hash)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cette photo est déjà ajoutée.'),
            backgroundColor: AppColors.accentOrange,
          ),
        );
      }
      return false;
    }
    if (bytes.lengthInBytes > 220 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo trop lourde : elle a été ignorée.'),
            backgroundColor: AppColors.accentOrange,
          ),
        );
      }
      return false;
    }
    setState(() {
      _photos.add(bytes);
      _photoHashes.add(hash);
      _existingPhotoUrls.add('');
      _dirty = true;
    });
    return true;
  }

  // ── Sélection de photos depuis la galerie du téléphone ────────
  Future<void> _pickPhotos() async {
    final remaining = kMaxPhotos - _photos.length;
    if (remaining <= 0) return;
    try {
      final files = await _picker.pickMultiImage(
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 60,
        limit: remaining,
      );
      if (files.isEmpty) return;
      var duplicates = 0;
      for (final f in files.take(remaining)) {
        final bytes = await f.readAsBytes();
        // Une même photo ne peut pas être ajoutée deux fois
        final hash = _hash(bytes);
        if (_photoHashes.contains(hash)) {
          duplicates++;
          continue;
        }
        // Sécurité : limiter le poids d'une photo (Firestore max 1 Mo/doc)
        if (bytes.lengthInBytes > 220 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                    'Une photo trop lourde a été ignorée (max ~200 Ko après compression).'),
                backgroundColor: AppColors.accentOrange,
              ),
            );
          }
          continue;
        }
        _photos.add(bytes);
        _photoHashes.add(hash);
        _existingPhotoUrls.add(''); // nouvelle photo : à envoyer
        _dirty = true;
      }
      if (duplicates > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(duplicates == 1
                ? 'Cette photo est déjà ajoutée : elle a été ignorée.'
                : '$duplicates photos en double ont été ignorées.'),
            backgroundColor: AppColors.accentOrange,
          ),
        );
      }
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Impossible d\'ouvrir la galerie. Réessayez.');
      }
    }
  }

  void _removePhoto(int index) {
    setState(() {
      _photos.removeAt(index);
      _photoHashes.removeAt(index);
      if (index < _existingPhotoUrls.length) {
        _existingPhotoUrls.removeAt(index);
      }
    });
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
      setState(() => _error = _isJob
          ? 'Veuillez indiquer le salaire proposé.'
          : 'Veuillez indiquer un prix.');
      return;
    }

    // Champs specifiques a la categorie
    final condition = (_isVehicle || _isProduct) ? _condition : '';
    final jobType = _isJob ? _jobType : '';
    final positionsCount =
        _isJob ? (int.tryParse(_positionsCtrl.text.trim()) ?? 1) : 1;
    double? salaryMax;
    if (_isJob && _priceType == 'fixed') {
      final maxTxt =
          _salaryMaxCtrl.text.trim().replaceAll(RegExp(r'[^\d]'), '');
      if (maxTxt.isNotEmpty) salaryMax = double.tryParse(maxTxt);
    }
    final quantity =
        _isProduct ? (int.tryParse(_quantityCtrl.text.trim()) ?? 1) : 1;
    // Quota épuisé : la publication n'est plus bloquée ici — l'annonce
    // sera créée puis réglée depuis l'écran de paiement.
    if (_photos.length < kMinPhotos) {
      setState(() => _error =
          'Ajoutez au moins une photo de votre article avant de publier.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    // Les photos sont envoyées sur Firebase Storage : Firestore ne
    // conserve que leur URL publique. Documents légers, chargement
    // rapide et vignette visible lors d'un partage WhatsApp.
    // L'identifiant est réservé avant l'envoi pour ranger les fichiers.
    final storageAdId = widget.editAd?.id ?? AdsService.instance.newAdId();

    List<String> photoUris;
    try {
      photoUris = await StorageService.instance.uploadAdPhotos(
        adId: storageAdId,
        photos: _photos,
        existingUrls: _existingPhotoUrls,
      );
      if (photoUris.length < _photos.length) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'Envoi des photos incomplet. Vérifiez votre connexion '
              'et réessayez.';
        });
        return;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Impossible d\'envoyer vos photos. '
            'Vérifiez votre connexion et réessayez.';
      });
      return;
    }

    // Une photo ne peut servir que pour une seule annonce
    try {
      final reused = await AdsService.instance.isPhotoReused(
          _photoHashes, photoUris,
          excludeAdId: widget.editAd?.id);
      if (reused) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'Une de vos photos est déjà utilisée dans une autre '
              'annonce. Chaque photo ne peut être utilisée qu\'une fois : '
              'ajoutez des photos différentes.';
        });
        return;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Vérification des photos impossible. '
            'Vérifiez votre connexion et réessayez.';
      });
      return;
    }

    String? err;
    // Vrai si le quota gratuit est épuisé : l'annonce devra être payée.
    bool payantAd = false;
    bool payeParSolde = false;
    String? nouvelleAnnonceId;
    if (_isEdit) {
      err = await AdsService.instance.updateAd(
        adId: widget.editAd!.id,
        title: title,
        description: desc,
        price: _priceType == 'fixed' ? double.tryParse(priceTxt) : null,
        isNegotiable: _priceType == 'negotiable',
        isFree: _priceType == 'free',
        category: _category!,
        location: _city,
        photos: photoUris,
        photoHashes: List.of(_photoHashes),
        currency: _currency,
        condition: condition,
        jobType: jobType,
        positionsCount: positionsCount,
        salaryMax: salaryMax,
        quantity: quantity,
      );
    } else {
      // Récupérer le profil pour nom + téléphone WhatsApp
      final user = AuthService.instance.currentUser;
      final profile = await AuthService.instance.fetchProfile();
      final sellerName = (profile?['name'] as String?) ??
          user?.displayName ??
          'Vendeur Tic-Tac';
      final sellerPhone = (profile?['phone'] as String?) ?? '';

      // ── Quota d'annonces de la période (vérifié à nouveau ici) ──
      // Quota épuisé : l'annonce est tout de même enregistrée, mais en
      // attente de paiement. L'utilisateur est ensuite guidé vers l'écran
      // de règlement Mobile Money.
      final quota = await QuotaService.instance.status();
      payantAd = !quota.canPublishFree;

      // Quota épuisé : si le portefeuille est suffisamment approvisionné,
      // l'annonce sera réglée sur le solde et mise en ligne aussitôt.
      //
      // ATTENTION : le solde n'est PAS débité ici. On se contente de
      // vérifier qu'il suffit. Le débit n'intervient qu'APRÈS la
      // création effective de l'annonce : un échec d'écriture ne doit
      // jamais faire perdre d'argent à l'utilisateur.
      double prixAnnonce = 0;
      if (payantAd) {
        prixAnnonce = (await SettingsService.instance.fetch()).adPriceUsd;
        if (prixAnnonce > 0) {
          final solde = await WalletService.instance.balance();
          if (solde + 1e-9 >= prixAnnonce) {
            payantAd = false;
            payeParSolde = true;
          }
        }
      }

      err = await AdsService.instance.publishAd(
        title: title,
        description: desc,
        price: _priceType == 'fixed' ? double.tryParse(priceTxt) : null,
        isNegotiable: _priceType == 'negotiable',
        isFree: _priceType == 'free',
        category: _category!,
        location: _city,
        sellerName: sellerName,
        sellerPhone: sellerPhone,
        userId: user?.uid ?? '',
        adId: storageAdId,
        photos: photoUris,
        photoHashes: List.of(_photoHashes),
        currency: _currency,
        // L'annonce payée sur le solde naît en attente : elle ne passera
        // « approuvée » qu'une fois le débit réellement encaissé.
        paymentStatus:
            (payantAd || payeParSolde) ? AdPayment.pending : AdPayment.free,
        promoFree: quota.promo,
        condition: condition,
        jobType: jobType,
        positionsCount: positionsCount,
        salaryMax: salaryMax,
        quantity: quantity,
      );

      // L'annonce existe : on peut débiter, puis la mettre en ligne.
      // Si le débit échoue (solde consommé entre-temps), l'annonce
      // bascule simplement en attente de paiement : rien n'est perdu.
      if (err == null && payeParSolde) {
        final adId = AdsService.instance.lastPublishedAdId ?? '';
        final debite = await WalletService.instance.debit(prixAnnonce);
        if (debite) {
          final miseEnLigne =
              await AdsService.instance.markPaidFromWallet(adId);
          if (miseEnLigne != null) {
            // Mise en ligne impossible : on rembourse immédiatement.
            await WalletService.instance.credit(prixAnnonce);
            payeParSolde = false;
            payantAd = true;
          }
        } else {
          payeParSolde = false;
          payantAd = true;
        }
      }

      // Décompter l'annonce du quota (sauf publication illimitée
      // ou annonce payante, qui ne consomme aucun crédit gratuit).
      if (err == null && !quota.promo && !payantAd && !payeParSolde) {
        await QuotaService.instance.consumeOne(quota);
      }
      if (err == null && payantAd) {
        nouvelleAnnonceId = AdsService.instance.lastPublishedAdId;
      }
    }

    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }

    // Annonce payante : on accompagne l'utilisateur vers le règlement
    // plutôt que de le laisser devant un simple message d'erreur.
    _published = true;
    await DraftService.instance.clear();
    if (!mounted) return;

    if (payeParSolde) {
      final reste = await WalletService.instance.balance();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(children: [
            Icon(Icons.check_circle_rounded, color: AppColors.primaryGreen),
            SizedBox(width: 10),
            Expanded(child: Text('Annonce en ligne')),
          ]),
          content: Text(
            'Votre annonce a été réglée sur votre solde et publiée '
            'immédiatement.\n\nSolde restant : '
            '${reste.toStringAsFixed(reste % 1 == 0 ? 0 : 2)} \$',
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Parfait'),
            ),
          ],
        ),
      );
      if (!mounted) return;
    }

    if (payantAd && nouvelleAnnonceId != null) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => PaymentScreen(
          adId: nouvelleAnnonceId!,
          adTitle: title,
        ),
      ));
      return;
    }

    Navigator.of(context).pop(true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text(_isEdit
                  ? 'Annonce modifiée avec succès !'
                  : 'Votre annonce est publiée !')),
        ]),
        backgroundColor: AppColors.primaryGreen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPopInvoked,
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Retour',
          onPressed: () => _onPopInvoked(false, null),
        ),
        title: Text(_isEdit ? 'Modifier l\'annonce' : 'Publier une annonce',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_isEdit && _quota != null) _quotaBanner(_quota!),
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
                          Icon(c.icon, size: 18, color: Color(c.colorValue)),
                          const SizedBox(width: 10),
                          Text(c.name, style: const TextStyle(fontSize: 14)),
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
                        child: Text(v, style: const TextStyle(fontSize: 14))))
                    .toList(),
                onChanged: (v) => setState(() => _city = v ?? kDefaultCity),
              ),
              const SizedBox(height: 16),

              // ── Vehicules : etat Neuf / Occasion ──
              if (_isVehicle) ...[
                _label('État du véhicule *'),
                Row(children: [
                  _conditionChip('neuf', 'Neuf'),
                  const SizedBox(width: 8),
                  _conditionChip('occasion', 'Occasion'),
                ]),
                const SizedBox(height: 16),
              ],

              // ── Produits : état Neuf / Occasion + quantité ──
              if (_isProduct) ...[
                _label('État *'),
                Row(children: [
                  _conditionChip('neuf', 'Neuf'),
                  const SizedBox(width: 8),
                  _conditionChip('occasion', 'Occasion'),
                ]),
                const SizedBox(height: 16),
                _label('Quantité disponible *'),
                TextField(
                  controller: _quantityCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _dec('Ex: 1'),
                ),
                const SizedBox(height: 16),
              ],

              // ── Emploi : type + nombre de postes ──
              if (_isJob) ...[
                _label('Type de travail *'),
                Row(children: [
                  _jobTypeChip('presentiel', 'Présentiel'),
                  const SizedBox(width: 8),
                  _jobTypeChip('distance', 'À distance'),
                  const SizedBox(width: 8),
                  _jobTypeChip('hybride', 'Hybride'),
                ]),
                const SizedBox(height: 16),
                _label('Nombre de postes *'),
                TextField(
                  controller: _positionsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _dec('Ex: 1'),
                ),
                const SizedBox(height: 16),
              ],

              _label(_isJob ? 'Salaire' : 'Prix'),
              Row(children: [
                _priceChip('fixed', _isJob ? 'Montant / plage' : 'Prix fixe'),
                const SizedBox(width: 8),
                _priceChip('negotiable', 'À négocier'),
                if (!_isJob) ...[
                  const SizedBox(width: 8),
                  _priceChip('free', 'Gratuit'),
                ],
              ]),
              if (_priceType == 'fixed') ...[
                const SizedBox(height: 10),
                // Sélecteur de devise : FC ou USD
                Row(children: [
                  const Icon(Icons.payments_outlined,
                      size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  const Text('Devise :',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary)),
                  const SizedBox(width: 10),
                  _currencyChip('FC', 'Franc Congolais'),
                  const SizedBox(width: 8),
                  _currencyChip('USD', 'Dollar US'),
                ]),
                const SizedBox(height: 10),
                TextField(
                  controller: _priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _dec(_isJob
                          ? (_currency == 'USD'
                              ? 'Salaire (ou minimum) en Dollars US'
                              : 'Salaire (ou minimum) en Francs Congolais')
                          : (_currency == 'USD'
                              ? 'Montant en Dollars US'
                              : 'Montant en Francs Congolais'))
                      .copyWith(suffixText: _currency == 'USD' ? '\$' : 'FC'),
                ),
                if (_isJob) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _salaryMaxCtrl,
                    keyboardType: TextInputType.number,
                    decoration: _dec('Salaire maximum (optionnel) — ex: 120')
                        .copyWith(suffixText: _currency == 'USD' ? '\$' : 'FC'),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Astuce : indiquez un minimum et un maximum pour afficher une plage (ex : 100 - 120 \$).',
                    style: TextStyle(fontSize: 11, color: AppColors.textLight),
                  ),
                ],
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

              _label('Photos (${_photos.length}/$kMaxPhotos) — '
                  '1 obligatoire, les suivantes facultatives'),
              _buildPhotoGrid(),
              const SizedBox(height: 6),
              Row(children: [
                Icon(
                  _photos.length < kMinPhotos
                      ? Icons.photo_camera_outlined
                      : Icons.check_circle_outline_rounded,
                  size: 14,
                  color: _photos.length < kMinPhotos
                      ? AppColors.textLight
                      : AppColors.primaryGreen,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    _photos.length < kMinPhotos
                        ? 'Ajoutez au moins 1 photo de votre article. Vous pouvez en mettre jusqu\'à $kMaxPhotos pour mieux le présenter.'
                        : '${_photos.length} photo${_photos.length > 1 ? 's' : ''} ajoutée${_photos.length > 1 ? 's' : ''}.',
                    style: TextStyle(
                        fontSize: 11.5,
                        color: _photos.length < kMinPhotos
                            ? AppColors.textLight
                            : AppColors.primaryGreen),
                  ),
                ),
              ]),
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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

              // Enregistrement manuel : l'utilisateur garde la main sur
              // son brouillon sans devoir quitter l'ecran pour le declencher.
              if (!_isEdit) ...[
                SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _saveDraftManually,
                    icon: const Icon(Icons.bookmark_border_rounded, size: 18),
                    label: const Text('Enregistrer le brouillon'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryGreen,
                      side: const BorderSide(color: AppColors.primaryGreen),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      textStyle: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],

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
                      : Icon(
                          _isEdit ? Icons.save_rounded : Icons.publish_rounded,
                          size: 20),
                  label: Text(
                      _busy
                          ? 'Enregistrement…'
                          : (_isEdit
                              ? 'Enregistrer les modifications'
                              : 'Publier l\'annonce'),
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

  String _quotaExhaustedMessage(FreeAdsQuota q) =>
      'Vous avez utilisé vos ${q.allowance} annonces gratuites du mois. '
      'Continuez à publier pour seulement '
      '${_prixAnnonce ?? '2 \$'} par annonce.';

  Widget _quotaBanner(FreeAdsQuota q) {
    final free = q.canPublishFree;
    final color = free ? AppColors.primaryGreen : AppColors.accentOrange;
    final text = q.promo
        ? 'Publication illimitée en ce moment.'
        : free
            ? 'Il vous reste ${q.remaining} annonce${q.remaining > 1 ? 's' : ''} '
                'sur ${q.allowance} pour cette période'
                '${q.isWelcome ? ' (offre de bienvenue)' : ''}.'
            : _quotaExhaustedMessage(q);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Icon(free ? Icons.card_giftcard_rounded : Icons.payments_outlined,
            size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 12.5, color: color, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }

  // ── Grille de photos : vignettes + bouton d'ajout ─────────────
  Widget _buildPhotoGrid() {
    return SizedBox(
      height: 86,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (int i = 0; i < _photos.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _photos[i],
                      width: 86,
                      height: 86,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                  ),
                  if (i == 0)
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primaryGreen,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('Principale',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  Positioned(
                    top: -6,
                    right: -6,
                    child: GestureDetector(
                      onTap: () => _removePhoto(i),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded,
                            size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_photos.length < kMaxPhotos)
            GestureDetector(
              onTap: _choosePhotoSource,
              child: Container(
                width: 86,
                height: 86,
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.primaryGreen.withValues(alpha: 0.4),
                      width: 1.4),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_photo_alternate_outlined,
                        color: AppColors.primaryGreen, size: 26),
                    SizedBox(height: 4),
                    Text('Ajouter',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryGreen)),
                  ],
                ),
              ),
            ),
        ],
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
        hintStyle: const TextStyle(fontSize: 13.5, color: AppColors.textLight),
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

  Widget _currencyChip(String value, String tooltip) {
    final selected = _currency == value;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () => setState(() => _currency = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryGreen
                : AppColors.primaryGreen.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: selected ? AppColors.primaryGreen : AppColors.divider),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
              value == 'USD' ? Icons.attach_money_rounded : Icons.money_rounded,
              size: 15,
              color: selected ? Colors.white : AppColors.primaryGreen,
            ),
            const SizedBox(width: 4),
            Text(value,
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppColors.textSecondary)),
          ]),
        ),
      ),
    );
  }

  Widget _conditionChip(String value, String label) {
    final selected = _condition == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _condition = value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryGreen
                : AppColors.primaryGreen.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: selected ? AppColors.primaryGreen : AppColors.divider),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textSecondary)),
        ),
      ),
    );
  }

  Widget _jobTypeChip(String value, String label) {
    final selected = _jobType == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _jobType = value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryGreen
                : AppColors.primaryGreen.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: selected ? AppColors.primaryGreen : AppColors.divider),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textSecondary)),
        ),
      ),
    );
  }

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
                color: selected ? AppColors.primaryGreen : AppColors.divider),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textSecondary)),
        ),
      ),
    );
  }
}
