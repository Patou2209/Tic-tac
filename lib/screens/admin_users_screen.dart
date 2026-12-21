import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

/// Liste des utilisateurs inscrits, réservée à l'administration.
///
/// Affiche le nombre total de comptes, permet de rechercher par nom ou
/// par numéro et de contacter un membre directement sur WhatsApp.
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<_UserRow> _users = [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Requête simple (sans orderBy) : aucun index composite nécessaire.
      final snap =
          await FirebaseFirestore.instance.collection('users').get();
      final rows = snap.docs.map((d) {
        final m = d.data();
        return _UserRow(
          id: d.id,
          name: (m['name'] as String?)?.trim() ?? '',
          phone: (m['phone'] as String?)?.trim() ??
              (m['login_phone'] as String?)?.trim() ??
              '',
          role: (m['role'] as String?)?.trim() ?? 'user',
          createdAt: m['created_at'] is Timestamp
              ? (m['created_at'] as Timestamp).toDate()
              : null,
        );
      }).toList();
      // Tri en mémoire : les inscriptions les plus récentes en premier.
      rows.sort((a, b) {
        final da = a.createdAt;
        final db = b.createdAt;
        if (da == null && db == null) return a.name.compareTo(b.name);
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });
      if (!mounted) return;
      setState(() {
        _users = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger les membres. Réessayez.';
        _loading = false;
      });
    }
  }

  List<_UserRow> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _users;
    return _users
        .where((u) =>
            u.name.toLowerCase().contains(q) ||
            u.phone.toLowerCase().contains(q))
        .toList();
  }

  Future<void> _whatsapp(String phone) async {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;
    final uri = Uri.parse('https://wa.me/$digits');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Membres',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Column(
        children: [
          _header(list.length),
          Expanded(child: _body(list)),
        ],
      ),
    );
  }

  Widget _header(int shown) {
    return Container(
      color: AppColors.primaryGreen,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.group_rounded, color: Colors.white, size: 22),
              const SizedBox(width: 8),
              Text(
                _loading
                    ? 'Chargement…'
                    : '${_users.length} membre${_users.length > 1 ? 's' : ''} inscrit${_users.length > 1 ? 's' : ''}',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              if (!_loading && _query.isNotEmpty)
                Text('$shown affiché${shown > 1 ? 's' : ''}',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Rechercher un nom ou un numéro',
              hintStyle: const TextStyle(
                  fontSize: 13.5, color: AppColors.textLight),
              prefixIcon: const Icon(Icons.search_rounded,
                  size: 20, color: AppColors.textLight),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      color: AppColors.textLight,
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(List<_UserRow> list) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 46, color: AppColors.textLight),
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
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_search_rounded,
                  size: 46, color: AppColors.textLight),
              const SizedBox(height: 14),
              Text(
                  _query.isEmpty
                      ? 'Aucun membre pour le moment.'
                      : 'Aucun membre ne correspond à « $_query ».',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary)),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primaryGreen,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _tile(list[i]),
      ),
    );
  }

  Widget _tile(_UserRow u) {
    final isAdmin = u.role == 'admin';
    final name = u.name.isNotEmpty ? u.name : 'Membre sans nom';
    final initial = name.characters.first.toUpperCase();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 23,
            backgroundColor: isAdmin
                ? AppColors.primaryGreen.withValues(alpha: 0.12)
                : const Color(0xFFEFF3F0),
            child: Text(initial,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: isAdmin
                        ? AppColors.primaryGreen
                        : AppColors.textSecondary)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary)),
                    ),
                    if (isAdmin) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primaryGreen,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Text('ADMIN',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  u.phone.isNotEmpty ? u.phone : 'Numéro non renseigné',
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary),
                ),
                if (u.createdAt != null) ...[
                  const SizedBox(height: 2),
                  Text('Inscrit le ${_fmtDate(u.createdAt!)}',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textLight)),
                ],
              ],
            ),
          ),
          if (u.phone.isNotEmpty)
            IconButton(
              tooltip: 'Contacter sur WhatsApp',
              onPressed: () => _whatsapp(u.phone),
              icon: const Icon(Icons.chat_rounded,
                  color: Color(0xFF25D366), size: 22),
            ),
        ],
      ),
    );
  }

  static String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class _UserRow {
  final String id;
  final String name;
  final String phone;
  final String role;
  final DateTime? createdAt;
  const _UserRow({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    this.createdAt,
  });
}
