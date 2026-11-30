import 'package:flutter/material.dart';
import '../models/ad_model.dart';
import '../services/ads_service.dart';
import '../services/admin_service.dart';
import '../services/auth_service.dart';
import '../services/notifications_service.dart';
import '../services/settings_service.dart';
import '../services/certification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_image.dart';
import 'admin_notifications_screen.dart';
import 'admin_promotions_tab.dart';
import 'detail_screen.dart';

/// Dashboard administrateur :
/// - Vue de toutes les annonces par catégorie (+ retrait / suppression)
/// - Validation des paiements Mobile Money
/// - Publicités affichées sur l'accueil
/// - Paramètres (prix d'une annonce, quota gratuit, numéros de paiement)
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<AdModel> _ads = [];
  bool _loading = true;
  String? _error;
  String _categoryFilter = 'Toutes';
  String _statusFilter = 'all'; // all | online | expired
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  int _usersCount = 0;
  List<Map<String, dynamic>> _certRequests = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    NotificationsService.instance.addListener(_onNotif);
    NotificationsService.instance.startWatching();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    NotificationsService.instance.removeListener(_onNotif);
    _searchCtrl.dispose();
    _tabs.dispose();
    super.dispose();
  }

  void _onNotif() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        AdsService.instance.fetchAll(forceRefresh: true),
        AdminService.instance.usersCount(),
        CertificationService.instance.pendingRequests(),
      ]);
      if (!mounted) return;
      setState(() {
        _ads = results[0] as List<AdModel>;
        _usersCount = results[1] as int;
        _certRequests = results[2] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger les annonces.';
        _loading = false;
      });
    }
  }

  List<AdModel> get _pendingPayments =>
      _ads.where((a) => a.paymentStatus == AdPayment.reviewing).toList();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        title: const Text('Administration',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        actions: [
          _bellButton(),
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          tabs: [
            const Tab(text: 'Annonces'),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Paiements'),
                  if (_pendingPayments.isNotEmpty ||
                      _certRequests.isNotEmpty) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.accentOrange,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                          '${_pendingPayments.length + _certRequests.length}',
                          style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w800)),
                    ),
                  ],
                ],
              ),
            ),
            const Tab(text: 'Publicités'),
            const Tab(text: 'Admins'),
            const Tab(text: 'Paramètres'),
          ],
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _errorView()
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _adsTab(),
                      _paymentsTab(),
                      const AdminPromotionsTab(),
                      const AdminManagementTab(),
                      AdminSettingsTab(onSaved: _load),
                    ],
                  ),
      ),
    );
  }

  // ─── Cloche de notifications ───────────────────────────────

  Widget _bellButton() {
    final unread = NotificationsService.instance.unreadCount;
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => const AdminNotificationsScreen()),
        );
        if (mounted) _load();
      },
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_outlined, size: 25),
          if (unread > 0)
            Positioned(
              top: -4,
              right: -5,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                      color: AppColors.primaryGreen, width: 1.2),
                ),
                constraints:
                    const BoxConstraints(minWidth: 16, minHeight: 15),
                child: Text(
                  unread > 99 ? '99+' : '$unread',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 9.5,
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      height: 1.2),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ─── Onglet 1 : toutes les annonces par catégorie ─────────────────

  Widget _adsTab() {
    final categories = <String>{'Toutes', ..._ads.map((a) => a.category)};

    // Filtre statut (via KPI cliquables)
    Iterable<AdModel> base = _ads;
    if (_statusFilter == 'online') {
      base = base.where((a) => a.isOnline);
    } else if (_statusFilter == 'expired') {
      base = base.where((a) => a.isExpired);
    }
    // Filtre catégorie
    if (_categoryFilter != 'Toutes') {
      base = base.where((a) => a.category == _categoryFilter);
    }
    // Recherche générale
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      base = base.where((a) =>
          a.title.toLowerCase().contains(q) ||
          a.description.toLowerCase().contains(q) ||
          a.category.toLowerCase().contains(q) ||
          a.sellerName.toLowerCase().contains(q) ||
          a.location.toLowerCase().contains(q));
    }
    final filtered = base.toList();

    final online = _ads.where((a) => a.isOnline).length;
    final expired = _ads.where((a) => a.isExpired).length;

    return RefreshIndicator(
      color: AppColors.primaryGreen,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        children: [
          // Statistiques — cliquables comme filtres
          Row(
            children: [
              _statCard('Total', '${_ads.length}', Icons.list_alt_rounded,
                  AppColors.primaryGreen,
                  selected: _statusFilter == 'all',
                  onTap: () => setState(() => _statusFilter = 'all')),
              const SizedBox(width: 10),
              _statCard('En ligne', '$online', Icons.public_rounded,
                  AppColors.badgeOnline,
                  selected: _statusFilter == 'online',
                  onTap: () => setState(() => _statusFilter =
                      _statusFilter == 'online' ? 'all' : 'online')),
              const SizedBox(width: 10),
              _statCard('Expirées', '$expired', Icons.timer_off_rounded,
                  Colors.red,
                  selected: _statusFilter == 'expired',
                  onTap: () => setState(() => _statusFilter =
                      _statusFilter == 'expired' ? 'all' : 'expired')),
              const SizedBox(width: 10),
              _statCard('Users', '$_usersCount', Icons.group_rounded,
                  Colors.indigo),
            ],
          ),
          const SizedBox(height: 12),

          // Barre de recherche générale
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Rechercher (titre, vendeur, catégorie, ville...)',
              hintStyle: const TextStyle(
                  fontSize: 13, color: AppColors.textLight),
              prefixIcon: const Icon(Icons.search_rounded, size: 21),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 19),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 11),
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
                borderSide: const BorderSide(
                    color: AppColors.primaryGreen, width: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Filtre par catégorie
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: categories
                  .map((c) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(c,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _categoryFilter == c
                                      ? Colors.white
                                      : AppColors.textSecondary)),
                          selected: _categoryFilter == c,
                          selectedColor: AppColors.primaryGreen,
                          backgroundColor: Colors.white,
                          onSelected: (_) =>
                              setState(() => _categoryFilter = c),
                        ),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 12),

          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Center(
                  child: Text(
                      _query.isNotEmpty
                          ? 'Aucune annonce ne correspond à « $_query ».'
                          : 'Aucune annonce pour ce filtre.',
                      style: const TextStyle(
                          color: AppColors.textSecondary))),
            )
          else
            ...filtered.map(_adminAdTile),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color,
      {bool selected = false, VoidCallback? onTap}) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected && onTap != null
                ? color.withValues(alpha: 0.1)
                : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected && onTap != null ? color : AppColors.divider,
                width: selected && onTap != null ? 1.6 : 1),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 5),
              Text(value,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: color)),
              Text(label,
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _adminAdTile(AdModel ad) {
    final Color stateColor;
    final String stateLabel;
    if (ad.isExpired) {
      stateColor = Colors.red;
      stateLabel = 'Expirée';
    } else if (!ad.isPaid) {
      stateColor = AppColors.badgeTopAd;
      stateLabel = ad.paymentLabel;
    } else if (!ad.isActive) {
      stateColor = Colors.blueGrey;
      stateLabel = ad.statusLabel;
    } else {
      stateColor = AppColors.badgeOnline;
      stateLabel = 'En ligne';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => DetailScreen(ad: ad))),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
              width: 54, height: 54, child: AdImage(ad.imageUrl)),
        ),
        title: Text(ad.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${ad.category} • ${ad.sellerName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5)),
            const SizedBox(height: 3),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: stateColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(stateLabel,
                      style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: stateColor)),
                ),
                const SizedBox(width: 6),
                Text(
                    ad.isExpired
                        ? 'expirée'
                        : '${ad.daysLeft}j restants',
                    style: const TextStyle(
                        fontSize: 10.5, color: AppColors.textLight)),
              ],
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded,
              color: AppColors.textSecondary),
          onSelected: (v) => _adminAction(ad, v),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: ad.isTopAd ? 'unfeature' : 'feature',
              child: Row(children: [
                Icon(
                    ad.isTopAd
                        ? Icons.star_border_rounded
                        : Icons.star_rounded,
                    size: 18,
                    color: AppColors.badgeTopAd),
                const SizedBox(width: 8),
                Text(ad.isTopAd
                    ? 'Retirer de la vedette'
                    : 'Mettre en vedette'),
              ]),
            ),
            if (ad.isExpired)
              const PopupMenuItem(
                value: 'renew',
                child: Row(children: [
                  Icon(Icons.autorenew_rounded,
                      size: 18, color: AppColors.primaryGreen),
                  SizedBox(width: 8),
                  Text('Renouveler l\'annonce'),
                ]),
              ),
            if (ad.isActive)
              const PopupMenuItem(
                value: 'remove',
                child: Row(children: [
                  Icon(Icons.visibility_off_rounded,
                      size: 18, color: Colors.orange),
                  SizedBox(width: 8),
                  Text('Retirer de la plateforme'),
                ]),
              )
            else
              const PopupMenuItem(
                value: 'restore',
                child: Row(children: [
                  Icon(Icons.visibility_rounded,
                      size: 18, color: AppColors.badgeOnline),
                  SizedBox(width: 8),
                  Text('Remettre en ligne'),
                ]),
              ),
            const PopupMenuItem(
              value: 'delete',
              child: Row(children: [
                Icon(Icons.delete_forever_rounded,
                    size: 18, color: Colors.red),
                SizedBox(width: 8),
                Text('Supprimer définitivement'),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _adminAction(AdModel ad, String action) async {
    String? err;
    if (action == 'feature' || action == 'unfeature') {
      err = await AdsService.instance.setFeatured(ad.id, action == 'feature');
      _snack(
          err ??
              (action == 'feature'
                  ? 'Annonce mise en vedette sur l\'accueil.'
                  : 'Annonce retirée de la vedette.'),
          err == null);
    } else if (action == 'remove') {
      err = await AdsService.instance.adminRemoveAd(ad.id);
      _snack(err ?? 'Annonce retirée de la plateforme.', err == null);
    } else if (action == 'restore') {
      err = await AdsService.instance.updateStatus(ad.id, AdStatus.active);
      _snack(err ?? 'Annonce remise en ligne.', err == null);
    } else if (action == 'renew') {
      err = await AdsService.instance.renewAd(ad.id);
      _snack(err ?? 'Annonce renouvelée avec succès.', err == null);
    } else if (action == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Supprimer définitivement ?'),
          content: Text('L\'annonce « ${ad.title} » sera supprimée '
              'définitivement. Cette action est irréversible.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Supprimer',
                    style: TextStyle(color: Colors.red))),
          ],
        ),
      );
      if (ok != true) return;
      err = await AdsService.instance.deleteAd(ad.id);
      _snack(err ?? 'Annonce supprimée.', err == null);
    }
    if (err == null) _load();
  }

  void _snack(String msg, bool success) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: success ? AppColors.primaryGreen : Colors.red,
    ));
  }

  // ─── Onglet 2 : paiements à valider ───────────────────────────────

  Widget _paymentsTab() {
    final pending = _pendingPayments;
    final certs = _certRequests;
    if (pending.isEmpty && certs.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primaryGreen,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 120),
            Icon(Icons.task_alt_rounded,
                size: 56, color: AppColors.badgeOnline),
            SizedBox(height: 12),
            Center(
                child: Text('Aucun paiement en attente de validation.',
                    style: TextStyle(color: AppColors.textSecondary))),
          ],
        ),
      );
    }
    return RefreshIndicator(
      color: AppColors.primaryGreen,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        children: [
          // ── Demandes de certification ──
          if (certs.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Certifications à valider',
                  style:
                      TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
            ),
            ...certs.map((c) => _CertRequestCard(data: c, onDone: _load)),
            const SizedBox(height: 10),
          ],
          // ── Paiements d'annonces ──
          if (pending.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Paiements d\'annonces',
                  style:
                      TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
            ),
            ...pending.map((ad) => _PaymentCard(ad: ad, onDone: _load)),
          ],
        ],
      ),
    );
  }

  Widget _errorView() => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _load, child: const Text('Réessayer')),
          ],
        ),
      );
}

/// Carte d'un paiement en attente de validation.
class _PaymentCard extends StatefulWidget {
  final AdModel ad;
  final VoidCallback onDone;
  const _PaymentCard({required this.ad, required this.onDone});

  @override
  State<_PaymentCard> createState() => _PaymentCardState();
}

class _PaymentCardState extends State<_PaymentCard> {
  Map<String, dynamic>? _info;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AdsService.instance.fetchPaymentInfo(widget.ad.id).then((d) {
      if (mounted) setState(() => _info = d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    final methodId = (_info?['payment_method'] as String?) ?? 'mpesa';
    final method = PaymentMethod.byId(methodId);
    final payer = (_info?['payment_payer_number'] as String?) ?? '—';
    final ref = (_info?['payment_reference'] as String?) ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.badgeTopAd, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                    width: 48, height: 48, child: AdImage(ad.imageUrl)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ad.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    Text('${ad.sellerName} • ${ad.priceDisplay}',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(method.asset,
                    height: 30, width: 44, fit: BoxFit.contain),
              ),
            ],
          ),
          const Divider(height: 18),
          _infoRow('Opérateur', method.name),
          _infoRow('Numéro payeur', payer),
          if (ref.isNotEmpty) _infoRow('Référence', ref),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _decide(false),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Rejeter'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : () => _decide(true),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Valider'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.badgeOnline,
                    foregroundColor: Colors.white,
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

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            SizedBox(
                width: 110,
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary))),
            Expanded(
                child: Text(value,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700))),
          ],
        ),
      );

  Future<void> _decide(bool approve) async {
    setState(() => _busy = true);
    final err = approve
        ? await AdsService.instance.approvePayment(widget.ad.id)
        : await AdsService.instance.rejectPayment(widget.ad.id);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(err ??
          (approve
              ? 'Paiement validé — annonce en ligne !'
              : 'Paiement rejeté.')),
      backgroundColor: err == null
          ? (approve ? AppColors.primaryGreen : Colors.orange)
          : Colors.red,
    ));
    if (err == null) widget.onDone();
  }
}

/// Carte d'une demande de certification en attente de validation.
class _CertRequestCard extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onDone;
  const _CertRequestCard({required this.data, required this.onDone});

  @override
  State<_CertRequestCard> createState() => _CertRequestCardState();
}

class _CertRequestCardState extends State<_CertRequestCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final name = (d['name'] as String?) ?? 'Utilisateur';
    final email = (d['email'] as String?) ?? '';
    final phone = (d['phone'] as String?) ?? '';
    final methodId =
        (d['certification_payment_method'] as String?) ?? 'mpesa';
    final method = PaymentMethod.byId(methodId);
    final payer = (d['certification_payer_number'] as String?) ?? '—';
    final ref = (d['certification_payment_reference'] as String?) ?? '';
    final initials = name.trim().isNotEmpty
        ? name.trim().split(' ').map((w) => w[0]).take(2).join().toUpperCase()
        : 'US';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1976D2), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor:
                    const Color(0xFF1976D2).withValues(alpha: 0.12),
                child: Text(initials,
                    style: const TextStyle(
                        color: Color(0xFF1976D2),
                        fontWeight: FontWeight.w800,
                        fontSize: 14)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.verified_rounded,
                            size: 15, color: Color(0xFF1976D2)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    if (email.isNotEmpty)
                      Text(email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary)),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(method.asset,
                    height: 30, width: 44, fit: BoxFit.contain),
              ),
            ],
          ),
          const Divider(height: 18),
          _infoRow('Demande', 'Badge de certification'),
          _infoRow('Opérateur', method.name),
          _infoRow('Numéro payeur', payer),
          if (ref.isNotEmpty) _infoRow('Référence', ref),
          if (phone.isNotEmpty) _infoRow('Téléphone', phone),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _decide(false),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Rejeter'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : () => _decide(true),
                  icon: const Icon(Icons.verified_rounded, size: 18),
                  label: const Text('Certifier'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1976D2),
                    foregroundColor: Colors.white,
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

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            SizedBox(
                width: 110,
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary))),
            Expanded(
                child: Text(value,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700))),
          ],
        ),
      );

  Future<void> _decide(bool approve) async {
    final uid = (widget.data['uid'] as String?) ?? '';
    if (uid.isEmpty) return;
    setState(() => _busy = true);
    final err = approve
        ? await CertificationService.instance.approve(uid)
        : await CertificationService.instance.reject(uid);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(err ??
          (approve
              ? 'Utilisateur certifié !'
              : 'Demande rejetée.')),
      backgroundColor: err == null
          ? (approve ? const Color(0xFF1976D2) : Colors.orange)
          : Colors.red,
    ));
    if (err == null) widget.onDone();
  }
}

/// Onglet Paramètres (prix, quota, numéros Mobile Money).
class AdminSettingsTab extends StatefulWidget {
  final VoidCallback onSaved;
  const AdminSettingsTab({super.key, required this.onSaved});

  @override
  State<AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<AdminSettingsTab> {
  final _priceFcCtrl = TextEditingController();
  final _priceUsdCtrl = TextEditingController();
  final _quotaCtrl = TextEditingController();
  final _welcomeCtrl = TextEditingController();
  final _periodCtrl = TextEditingController();
  final _mpesaCtrl = TextEditingController();
  final _orangeCtrl = TextEditingController();
  final _airtelCtrl = TextEditingController();
  final _certFcCtrl = TextEditingController();
  final _certUsdCtrl = TextEditingController();
  final _validityCtrl = TextEditingController();
  final _contactWaCtrl = TextEditingController();
  final _contactAddrCtrl = TextEditingController();
  bool _promoFreeAds = false;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = await SettingsService.instance.fetch(forceRefresh: true);
    if (!mounted) return;
    _priceFcCtrl.text = s.adPriceFc.toInt().toString();
    _priceUsdCtrl.text = s.adPriceUsd % 1 == 0
        ? s.adPriceUsd.toInt().toString()
        : s.adPriceUsd.toString();
    _quotaCtrl.text = s.freeAdsPerMonth.toString();
    _welcomeCtrl.text = s.welcomeFreeAds.toString();
    _periodCtrl.text = s.freeAdsPeriodDays.toString();
    _mpesaCtrl.text = s.mpesaNumber;
    _orangeCtrl.text = s.orangeNumber;
    _airtelCtrl.text = s.airtelNumber;
    _certFcCtrl.text = s.certPriceFc.toInt().toString();
    _certUsdCtrl.text = s.certPriceUsd % 1 == 0
        ? s.certPriceUsd.toInt().toString()
        : s.certPriceUsd.toString();
    _validityCtrl.text = s.adValidityDays.toString();
    _contactWaCtrl.text = s.contactWhatsapp;
    _contactAddrCtrl.text = s.contactAddress;
    _promoFreeAds = s.promoFreeAds;
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _priceFcCtrl.dispose();
    _priceUsdCtrl.dispose();
    _quotaCtrl.dispose();
    _welcomeCtrl.dispose();
    _periodCtrl.dispose();
    _mpesaCtrl.dispose();
    _orangeCtrl.dispose();
    _airtelCtrl.dispose();
    _certFcCtrl.dispose();
    _certUsdCtrl.dispose();
    _validityCtrl.dispose();
    _contactWaCtrl.dispose();
    _contactAddrCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    int? posInt(TextEditingController c, {int min = 0}) {
      final v = int.tryParse(c.text.trim());
      return (v == null || v < min) ? null : v;
    }

    final validity = posInt(_validityCtrl, min: 1);
    final period = posInt(_periodCtrl, min: 1);
    final quota = posInt(_quotaCtrl);
    final welcome = posInt(_welcomeCtrl);
    if (validity == null || period == null || quota == null || welcome == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Vérifiez les nombres saisis : durée et période '
            '≥ 1 jour, quotas ≥ 0.'),
        backgroundColor: Colors.red,
      ));
      return;
    }
    setState(() => _busy = true);
    // Valeurs gérées dans d'autres onglets (Publicités) : conservées.
    final current = await SettingsService.instance.fetch(forceRefresh: true);
    final settings = AppSettings(
      adPriceFc: double.tryParse(_priceFcCtrl.text.trim()) ?? 5000,
      adPriceUsd: double.tryParse(_priceUsdCtrl.text.trim()) ?? 2,
      freeAdsPerMonth: quota,
      welcomeFreeAds: welcome,
      freeAdsPeriodDays: period,
      mpesaNumber: _mpesaCtrl.text.trim(),
      orangeNumber: _orangeCtrl.text.trim(),
      airtelNumber: _airtelCtrl.text.trim(),
      certPriceFc: double.tryParse(_certFcCtrl.text.trim()) ?? 25000,
      certPriceUsd: double.tryParse(_certUsdCtrl.text.trim()) ?? 10,
      adValidityDays: validity,
      contactWhatsapp: _contactWaCtrl.text.trim(),
      contactAddress: _contactAddrCtrl.text.trim(),
      promoFreeAds: _promoFreeAds,
      promotionsEnabled: current.promotionsEnabled,
      promotionsRotationSeconds: current.promotionsRotationSeconds,
    );
    final err = await SettingsService.instance.save(settings);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(err ?? 'Paramètres enregistrés !'),
      backgroundColor: err == null ? AppColors.primaryGreen : Colors.red,
    ));
    if (err == null) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tarification des annonces',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                  child: _field(_priceFcCtrl, 'Prix (FC)',
                      Icons.money_rounded, TextInputType.number)),
              const SizedBox(width: 10),
              Expanded(
                  child: _field(_priceUsdCtrl, 'Prix (\$)',
                      Icons.attach_money_rounded, TextInputType.number)),
            ],
          ),
          const SizedBox(height: 12),
          _field(_validityCtrl, 'Durée de validité d\'une annonce (jours)',
              Icons.timer_outlined, TextInputType.number),
          const SizedBox(height: 4),
          const Text(
            'S\'applique aux nouvelles annonces et aux renouvellements '
            '(30 jours par défaut).',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          const Text('Annonces gratuites',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text(
            'À la création du compte, l\'utilisateur reçoit des annonces '
            'offertes. Ensuite, à chaque nouvelle période (comptée depuis '
            'son inscription), il reçoit un nouveau quota gratuit. '
            'Les annonces non utilisées ne sont pas reportées.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          _field(_welcomeCtrl, 'Annonces offertes à la création du compte',
              Icons.celebration_rounded, TextInputType.number),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child: _field(_quotaCtrl, 'Gratuites / période',
                      Icons.card_giftcard_rounded, TextInputType.number)),
              const SizedBox(width: 10),
              Expanded(
                  child: _field(_periodCtrl, 'Période (jours)',
                      Icons.event_repeat_rounded, TextInputType.number)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.divider),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SwitchListTile(
              value: _promoFreeAds,
              onChanged: (v) => setState(() => _promoFreeAds = v),
              activeThumbColor: AppColors.primaryGreen,
              title: const Text('Promotion : annonces gratuites',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
              subtitle: const Text(
                  'Pendant la promotion, toutes les annonces sont '
                  'publiées gratuitement (quota ignoré).',
                  style: TextStyle(
                      fontSize: 11.5, color: AppColors.textSecondary)),
            ),
          ),
          const SizedBox(height: 24),
          const Text('Contact de l\'équipe Tic-Tac',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text(
            'Affichés dans le bouton « Contact » de l\'application. '
            'Le numéro ouvre WhatsApp.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          _field(_contactWaCtrl, 'Numéro WhatsApp (ex: +243970000000)',
              Icons.chat_outlined, TextInputType.phone),
          const SizedBox(height: 12),
          _field(_contactAddrCtrl, 'Adresse physique',
              Icons.location_on_outlined, TextInputType.text),
          const SizedBox(height: 24),
          const Text('Certification des utilisateurs',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text(
            'Prix que paie un utilisateur pour obtenir le badge certifié.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                  child: _field(_certFcCtrl, 'Prix certification (FC)',
                      Icons.verified_rounded, TextInputType.number)),
              const SizedBox(width: 10),
              Expanded(
                  child: _field(_certUsdCtrl, 'Prix certification (\$)',
                      Icons.verified_outlined, TextInputType.number)),
            ],
          ),
          const SizedBox(height: 24),
          const Text('Numéros de paiement Mobile Money',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          _moneyField(_mpesaCtrl, 'Numéro M-Pesa', 'assets/images/mpesa.png'),
          const SizedBox(height: 12),
          _moneyField(_orangeCtrl, 'Numéro Orange Money',
              'assets/images/orange_money.png'),
          const SizedBox(height: 12),
          _moneyField(_airtelCtrl, 'Numéro Airtel Money',
              'assets/images/airtel_money.png'),
          const SizedBox(height: 26),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _busy ? null : _save,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_rounded, size: 20),
              label: Text(_busy ? 'Enregistrement...' : 'Enregistrer',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _field(TextEditingController c, String label, IconData icon,
          TextInputType type) =>
      TextField(
        controller: c,
        keyboardType: type,
        decoration: InputDecoration(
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
        ),
      );

  Widget _moneyField(TextEditingController c, String label, String asset) =>
      TextField(
        controller: c,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Padding(
            padding: const EdgeInsets.all(10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.asset(asset, width: 32, fit: BoxFit.contain),
            ),
          ),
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
        ),
      );
}

/// Onglet de gestion des administrateurs.
/// L'admin principal (initial_admin == true) ne peut pas être supprimé.
class AdminManagementTab extends StatefulWidget {
  const AdminManagementTab({super.key});

  @override
  State<AdminManagementTab> createState() => _AdminManagementTabState();
}

class _AdminManagementTabState extends State<AdminManagementTab> {
  List<Map<String, dynamic>> _admins = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final admins = await AdminService.instance.fetchAdmins();
    if (!mounted) return;
    setState(() {
      _admins = admins;
      _loading = false;
    });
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
                child: Text('Administrateurs',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              ElevatedButton.icon(
                onPressed: _openCreateSheet,
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('Ajouter'),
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
            'Un administrateur peut gérer les annonces, valider les '
            'paiements et modifier les paramètres. Il ne peut ni publier '
            'd\'annonces, ni avoir de favoris.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          if (_admins.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 50),
              child: Center(
                  child: Text('Aucun administrateur trouvé.',
                      style: TextStyle(color: AppColors.textSecondary))),
            )
          else
            ..._admins.map(_adminTile),
        ],
      ),
    );
  }

  Widget _adminTile(Map<String, dynamic> a) {
    final isInitial = a['initial_admin'] == true;
    final name = (a['name'] as String?) ?? 'Admin';
    final email = (a['email'] as String?) ?? '';
    final phone = (a['phone'] as String?) ?? '';
    final isMe = a['uid'] == AuthService.instance.currentUser?.uid;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isInitial
                ? AppColors.accentOrange.withValues(alpha: 0.5)
                : AppColors.divider),
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: (isInitial
                  ? AppColors.accentOrange
                  : AppColors.primaryGreen)
              .withValues(alpha: 0.12),
          child: Icon(
              isInitial
                  ? Icons.shield_rounded
                  : Icons.admin_panel_settings_rounded,
              size: 20,
              color: isInitial
                  ? AppColors.accentOrange
                  : AppColors.primaryGreen),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
            ),
            if (isInitial) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accentOrange,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('PRINCIPAL',
                    style: TextStyle(
                        fontSize: 8.5,
                        color: Colors.white,
                        fontWeight: FontWeight.w800)),
              ),
            ],
            if (isMe) ...[
              const SizedBox(width: 6),
              const Text('(vous)',
                  style: TextStyle(
                      fontSize: 11, color: AppColors.textSecondary)),
            ],
          ],
        ),
        subtitle: Text(
            [phone, email].where((v) => v.isNotEmpty).join('\n'),
            style: const TextStyle(fontSize: 11.5)),
        isThreeLine: phone.isNotEmpty && email.isNotEmpty,
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded,
              color: AppColors.textSecondary),
          onSelected: (v) => v == 'edit' ? _openEditSheet(a) : _confirmDelete(a),
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'edit',
              child: Row(children: [
                Icon(Icons.edit_rounded,
                    size: 18, color: AppColors.primaryGreen),
                SizedBox(width: 8),
                Text('Modifier'),
              ]),
            ),
            if (!isInitial)
              const PopupMenuItem(
                value: 'delete',
                child: Row(children: [
                  Icon(Icons.person_remove_rounded,
                      size: 18, color: Colors.red),
                  SizedBox(width: 8),
                  Text('Supprimer'),
                ]),
              ),
          ],
        ),
      ),
    );
  }

  // ── Création ──────────────────────────────────────────────

  void _openCreateSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AdminFormSheet(onDone: _load),
    );
  }

  // ── Modification ──────────────────────────────────────────

  void _openEditSheet(Map<String, dynamic> a) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AdminFormSheet(existing: a, onDone: _load),
    );
  }

  // ── Suppression ───────────────────────────────────────────

  Future<void> _confirmDelete(Map<String, dynamic> a) async {
    if (a['initial_admin'] == true) {
      _snack('L\'administrateur principal ne peut pas être supprimé.', false);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Supprimer cet administrateur ?'),
        content: Text('« ${a['name'] ?? a['email']} » perdra ses droits '
            'd\'administration. Son compte redeviendra un compte '
            'utilisateur normal.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Supprimer',
                  style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true) return;
    final err = await AdminService.instance.deleteAdmin(a['uid'] as String);
    _snack(err ?? 'Administrateur supprimé.', err == null);
    if (err == null) _load();
  }

  void _snack(String msg, bool success) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: success ? AppColors.primaryGreen : Colors.red,
    ));
  }
}

/// Bottom sheet de création / modification d'un administrateur.
class _AdminFormSheet extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final VoidCallback onDone;
  const _AdminFormSheet({this.existing, required this.onDone});

  @override
  State<_AdminFormSheet> createState() => _AdminFormSheetState();
}

class _AdminFormSheetState extends State<_AdminFormSheet> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      _nameCtrl.text = (widget.existing!['name'] as String?) ?? '';
      _phoneCtrl.text = (widget.existing!['phone'] as String?) ?? '';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (_isEdit && name.isEmpty) {
      _err('Entrez le nom de l\'administrateur.');
      return;
    }
    if (!_isEdit && _phoneCtrl.text.trim().isEmpty) {
      _err('Entrez le numéro de téléphone du compte.');
      return;
    }
    setState(() => _busy = true);
    final String? error;
    if (_isEdit) {
      error = await AdminService.instance.updateAdmin(
        widget.existing!['uid'] as String,
        name: name,
        phone: _phoneCtrl.text,
      );
    } else {
      error = await AdminService.instance.promoteByPhone(_phoneCtrl.text);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      _err(error);
      return;
    }
    Navigator.pop(context);
    widget.onDone();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(_isEdit
          ? 'Administrateur modifié.'
          : 'Administrateur ajouté avec succès !'),
      backgroundColor: AppColors.primaryGreen,
    ));
  }

  void _err(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 16),
            Text(
                _isEdit
                    ? 'Modifier l\'administrateur'
                    : 'Nouvel administrateur',
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
                _isEdit
                    ? 'Modifiez le nom ou le téléphone.'
                    : 'Entrez le numéro de téléphone d\'un compte existant : '
                        'il recevra tous les droits d\'administration. La '
                        'personne doit s\'être connectée au moins une fois.',
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            if (_isEdit) ...[
              _input(_nameCtrl, 'Nom complet', Icons.person_outline_rounded),
              const SizedBox(height: 12),
            ],
            _input(
                _phoneCtrl,
                _isEdit
                    ? 'Téléphone de contact'
                    : 'Numéro de téléphone (ex : 0812345678)',
                Icons.phone_outlined,
                type: TextInputType.phone),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _busy ? null : _submit,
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
                    : Text(_isEdit ? 'Enregistrer' : 'Ajouter l\'administrateur',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _input(TextEditingController c, String label, IconData icon,
          {TextInputType type = TextInputType.text}) =>
      TextField(
        controller: c,
        keyboardType: type,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 20),
          border:
              OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
}
