import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/promotions_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_image.dart';

/// Onglet admin « Publicités » : bannières sponsorisées de l'accueil.
/// - Réglages globaux : affichage on/off, vitesse de défilement
/// - Liste des publicités : création, modification, activation, suppression
class AdminPromotionsTab extends StatefulWidget {
  const AdminPromotionsTab({super.key});

  @override
  State<AdminPromotionsTab> createState() => _AdminPromotionsTabState();
}

class _AdminPromotionsTabState extends State<AdminPromotionsTab> {
  List<Promotion> _promos = [];
  AppSettings _settings = const AppSettings();
  bool _loading = true;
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
      final results = await Future.wait([
        PromotionsService.instance.fetchAll(),
        SettingsService.instance.fetch(forceRefresh: true),
      ]);
      if (!mounted) return;
      setState(() {
        _promos = results[0] as List<Promotion>;
        _settings = results[1] as AppSettings;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger les publicités. Vérifiez les règles '
            'Firestore de la collection « promotions ».';
      });
    }
  }

  Future<void> _saveDisplaySettings(
      {bool? enabled, int? rotationSeconds}) async {
    final s = await SettingsService.instance.fetch(forceRefresh: true);
    final updated = AppSettings(
      adPriceFc: s.adPriceFc,
      adPriceUsd: s.adPriceUsd,
      freeAdsPerMonth: s.freeAdsPerMonth,
      welcomeFreeAds: s.welcomeFreeAds,
      freeAdsPeriodDays: s.freeAdsPeriodDays,
      mpesaNumber: s.mpesaNumber,
      orangeNumber: s.orangeNumber,
      airtelNumber: s.airtelNumber,
      certPriceFc: s.certPriceFc,
      certPriceUsd: s.certPriceUsd,
      adValidityDays: s.adValidityDays,
      contactWhatsapp: s.contactWhatsapp,
      contactAddress: s.contactAddress,
      promoFreeAds: s.promoFreeAds,
      promotionsEnabled: enabled ?? s.promotionsEnabled,
      promotionsRotationSeconds: rotationSeconds ?? s.promotionsRotationSeconds,
    );
    final err = await SettingsService.instance.save(updated);
    if (!mounted) return;
    if (err != null) {
      _snack(err, false);
    } else {
      setState(() => _settings = updated);
    }
  }

  void _snack(String msg, bool ok) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: ok ? AppColors.primaryGreen : Colors.red,
    ));
  }

  Future<void> _openEditor([Promotion? existing]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PromotionFormSheet(
        existing: existing,
        nextOrder: _promos.isEmpty
            ? 0
            : _promos.map((p) => p.order).reduce((a, b) => a > b ? a : b) + 1,
      ),
    );
    if (saved == true) {
      _snack(
          existing == null ? 'Publicité créée.' : 'Publicité modifiée.', true);
      _load();
    }
  }

  Future<void> _confirmDelete(Promotion p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Supprimer cette publicité ?'),
        content: Text('« ${p.title} » ne sera plus affichée.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('Supprimer', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true) return;
    final err = await PromotionsService.instance.delete(p.id);
    _snack(err ?? 'Publicité supprimée.', err == null);
    if (err == null) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      color: AppColors.primaryGreen,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Publicités de l\'accueil',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              ElevatedButton.icon(
                onPressed: () => _openEditor(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nouvelle'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Une bannière compacte « Sponsorisé » sous les catégories. '
            'Les publicités en ligne défilent lentement ; l\'utilisateur '
            'peut masquer la bannière.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          _displaySettingsCard(),
          const SizedBox(height: 14),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red, fontSize: 12.5)),
            )
          else if (_promos.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(
                child: Text('Aucune publicité pour le moment.',
                    style: TextStyle(color: AppColors.textSecondary)),
              ),
            )
          else
            ..._promos.map(_promoTile),
        ],
      ),
    );
  }

  Widget _displaySettingsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          SwitchListTile(
            value: _settings.promotionsEnabled,
            onChanged: (v) => _saveDisplaySettings(enabled: v),
            activeThumbColor: AppColors.primaryGreen,
            title: const Text('Afficher les publicités',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            subtitle: const Text(
                'Désactivez pour masquer toutes les bannières.',
                style:
                    TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          ),
          const Divider(height: 1),
          ListTile(
            title: const Text('Défilement automatique',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            subtitle: Text(
                'Une publicité toutes les '
                '${_settings.promotionsRotationSeconds} secondes',
                style: const TextStyle(
                    fontSize: 11.5, color: AppColors.textSecondary)),
            trailing: DropdownButton<int>(
              value: const [4, 6, 8, 10, 15, 20]
                      .contains(_settings.promotionsRotationSeconds)
                  ? _settings.promotionsRotationSeconds
                  : 6,
              underline: const SizedBox.shrink(),
              items: const [4, 6, 8, 10, 15, 20]
                  .map((v) => DropdownMenuItem(value: v, child: Text('$v s')))
                  .toList(),
              onChanged: (v) {
                if (v != null) _saveDisplaySettings(rotationSeconds: v);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _promoTile(Promotion p) {
    final live = p.isLive;
    final statusColor = live
        ? AppColors.badgeOnline
        : (p.active ? AppColors.badgeTopAd : AppColors.textLight);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
        onTap: () => _openEditor(p),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 64,
            height: 44,
            child: p.image.isNotEmpty
                ? AdImage(p.image, fit: BoxFit.cover)
                : ColoredBox(
                    color: Color(p.colorValue),
                    child: const Icon(Icons.campaign_rounded,
                        color: Colors.white, size: 20)),
          ),
        ),
        title: Text(p.title.isEmpty ? '(Sans titre)' : p.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        subtitle: Row(children: [
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(p.statusLabel,
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor)),
          ),
          if (p.endsAt != null) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text('jusqu\'au ${_fmtDate(p.endsAt!)}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11)),
            ),
          ],
        ]),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded,
              color: AppColors.textSecondary),
          onSelected: (v) async {
            if (v == 'edit') {
              _openEditor(p);
            } else if (v == 'toggle') {
              final err =
                  await PromotionsService.instance.setActive(p.id, !p.active);
              _snack(
                  err ??
                      (p.active
                          ? 'Publicité désactivée.'
                          : 'Publicité activée.'),
                  err == null);
              if (err == null) _load();
            } else if (v == 'delete') {
              _confirmDelete(p);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('Modifier')),
            PopupMenuItem(
                value: 'toggle',
                child: Text(p.active ? 'Désactiver' : 'Activer')),
            const PopupMenuItem(
                value: 'delete',
                child: Text('Supprimer', style: TextStyle(color: Colors.red))),
          ],
        ),
      ),
    );
  }
}

String _fmtDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Formulaire de création / modification d'une publicité.
class _PromotionFormSheet extends StatefulWidget {
  final Promotion? existing;
  final int nextOrder;
  const _PromotionFormSheet({this.existing, required this.nextOrder});

  @override
  State<_PromotionFormSheet> createState() => _PromotionFormSheetState();
}

class _PromotionFormSheetState extends State<_PromotionFormSheet> {
  static const _colors = [
    0xFF1565C0,
    0xFF0E6B2D,
    0xFFFF5733,
    0xFF6A1B9A,
    0xFF00838F,
    0xFF37474F,
  ];

  final _titleCtrl = TextEditingController();
  final _subtitleCtrl = TextEditingController();
  final _ctaCtrl = TextEditingController();
  final _linkCtrl = TextEditingController();
  final _orderCtrl = TextEditingController();
  String _image = '';
  int _color = _colors.first;
  bool _active = true;
  DateTime? _startsAt;
  DateTime? _endsAt;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _orderCtrl.text = '${p?.order ?? widget.nextOrder}';
    if (p != null) {
      _titleCtrl.text = p.title;
      _subtitleCtrl.text = p.subtitle;
      _ctaCtrl.text = p.ctaLabel;
      _linkCtrl.text = p.link;
      _image = p.image;
      _color = p.colorValue;
      _active = p.active;
      _startsAt = p.startsAt;
      _endsAt = p.endsAt;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _ctaCtrl.dispose();
    _linkCtrl.dispose();
    _orderCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 500,
        imageQuality: 65,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.lengthInBytes > 350 * 1024) {
        setState(() => _error =
            'Image trop lourde (max ~350 Ko après compression). Choisissez-en une plus légère.');
        return;
      }
      setState(() {
        _image = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        _error = null;
      });
    } catch (_) {
      setState(() => _error = 'Impossible d\'ouvrir la galerie.');
    }
  }

  Future<void> _pickDate(bool start) async {
    final now = DateTime.now();
    final initial = (start ? _startsAt : _endsAt) ?? now;
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (d == null) return;
    setState(() {
      if (start) {
        _startsAt = DateTime(d.year, d.month, d.day);
      } else {
        _endsAt = DateTime(d.year, d.month, d.day, 23, 59, 59);
      }
    });
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Le titre est obligatoire.');
      return;
    }
    final link = _linkCtrl.text.trim();
    if (link.isNotEmpty &&
        !link.startsWith('https://') &&
        !link.startsWith('http://') &&
        link.replaceAll(RegExp(r'[^0-9]'), '').length < 9) {
      setState(() => _error =
          'Lien invalide : saisissez une adresse https://… ou un numéro WhatsApp.');
      return;
    }
    if (_startsAt != null && _endsAt != null && _endsAt!.isBefore(_startsAt!)) {
      setState(
          () => _error = 'La date de fin doit être après la date de début.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await PromotionsService.instance.save(Promotion(
      id: widget.existing?.id ?? '',
      title: _titleCtrl.text,
      subtitle: _subtitleCtrl.text,
      ctaLabel: _ctaCtrl.text,
      link: link,
      image: _image,
      colorValue: _color,
      active: _active,
      startsAt: _startsAt,
      endsAt: _endsAt,
      order: int.tryParse(_orderCtrl.text.trim()) ?? widget.nextOrder,
    ));
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                  widget.existing == null
                      ? 'Nouvelle publicité'
                      : 'Modifier la publicité',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              // Aperçu / image
              GestureDetector(
                onTap: _pickImage,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 110,
                    child: _image.isNotEmpty
                        ? Stack(fit: StackFit.expand, children: [
                            AdImage(_image, fit: BoxFit.cover),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: InkWell(
                                onTap: () => setState(() => _image = ''),
                                child: const CircleAvatar(
                                  radius: 13,
                                  backgroundColor: Colors.black54,
                                  child: Icon(Icons.close_rounded,
                                      size: 15, color: Colors.white),
                                ),
                              ),
                            ),
                          ])
                        : ColoredBox(
                            color: Color(_color).withValues(alpha: 0.12),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_photo_alternate_outlined,
                                    color: Color(_color), size: 28),
                                const SizedBox(height: 4),
                                Text('Image (optionnelle) — format bannière',
                                    style: TextStyle(
                                        fontSize: 12, color: Color(_color))),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
              if (_image.isEmpty) ...[
                const SizedBox(height: 10),
                const Text('Couleur de fond (sans image)',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 6),
                Row(
                  children: _colors
                      .map((c) => GestureDetector(
                            onTap: () => setState(() => _color = c),
                            child: Container(
                              margin: const EdgeInsets.only(right: 8),
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: Color(c),
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: _color == c
                                        ? AppColors.textPrimary
                                        : Colors.transparent,
                                    width: 2.5),
                              ),
                            ),
                          ))
                      .toList(),
                ),
              ],
              const SizedBox(height: 14),
              _input(_titleCtrl, 'Titre *', maxLength: 50),
              _input(_subtitleCtrl, 'Texte (optionnel)', maxLength: 90),
              _input(_linkCtrl,
                  'Lien au clic : https://… ou numéro WhatsApp (optionnel)',
                  type: TextInputType.url),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                    child: _input(_ctaCtrl, 'Bouton (ex : Découvrir)',
                        maxLength: 20)),
                const SizedBox(width: 10),
                SizedBox(
                    width: 90,
                    child: _input(_orderCtrl, 'Ordre',
                        type: TextInputType.number)),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(
                    child: _dateButton(
                        'Début',
                        _startsAt,
                        () => _pickDate(true),
                        () => setState(() => _startsAt = null))),
                const SizedBox(width: 10),
                Expanded(
                    child: _dateButton('Fin', _endsAt, () => _pickDate(false),
                        () => setState(() => _endsAt = null))),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                activeThumbColor: AppColors.primaryGreen,
                title: const Text('Active',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(_error!,
                      style:
                          const TextStyle(color: Colors.red, fontSize: 12.5)),
                ),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _busy ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Text('Enregistrer',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dateButton(String label, DateTime? value, VoidCallback onPick,
      VoidCallback onClear) {
    return OutlinedButton(
      onPressed: onPick,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Row(children: [
        const Icon(Icons.event_rounded, size: 16),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
              value == null ? '$label : aucune' : '$label : ${_fmtDate(value)}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5)),
        ),
        if (value != null)
          InkWell(
              onTap: onClear, child: const Icon(Icons.close_rounded, size: 16)),
      ]),
    );
  }

  Widget _input(TextEditingController c, String label,
          {TextInputType type = TextInputType.text, int? maxLength}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: TextField(
          controller: c,
          keyboardType: type,
          maxLength: maxLength,
          decoration: InputDecoration(
            labelText: label,
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      );
}
