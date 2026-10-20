import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/ads_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import 'edit_profile_screen.dart';
import 'my_ads_screen.dart';
import 'favorites_screen.dart';
import 'admin_dashboard_screen.dart';
import 'certification_screen.dart';
import '../services/certification_service.dart';

/// Écran "Mon Compte" — affiché après connexion.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  Map<String, dynamic>? _profile;
  String _certStatus = CertStatus.none;
  bool _loading = true;
  int _usedThisMonth = 0;
  int _freeQuota = 2;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await AuthService.instance.fetchProfile();
    final cert = await CertificationService.instance.myStatus();
    final isAdmin = (p?['role'] as String?) == 'admin';
    // Quota du mois
    int used = 0;
    int quota = 2;
    final uid = AuthService.instance.currentUser?.uid;
    if (uid != null && !isAdmin) {
      try {
        final results = await Future.wait([
          AdsService.instance.countThisMonth(uid),
          SettingsService.instance
              .fetch()
              .then((s) => s.freeAdsPerMonth),
        ]);
        used = results[0];
        quota = results[1];
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _profile = p;
        _certStatus = cert;
        _usedThisMonth = used;
        _freeQuota = quota;
        _loading = false;
      });
    }
  }

  Uint8List? get _photoBytes {
    final p = _profile?['photo'] as String? ?? '';
    if (p.startsWith('data:image')) {
      try {
        return base64Decode(p.split(',').last);
      } catch (_) {}
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final name = _profile?['name'] as String? ??
        user?.displayName ??
        user?.email?.split('@').first ??
        'Utilisateur';
    final email = user?.email ?? '';
    final role = _profile?['role'] as String? ?? 'user';
    final phone = _profile?['phone'] as String? ?? '';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        title: const Text('Mon Compte',
            style: TextStyle(fontWeight: FontWeight.w800)),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                  color: AppColors.primaryGreen, strokeWidth: 2.5))
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // ── Carte profil ─────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor:
                              AppColors.primaryGreen.withValues(alpha: 0.12),
                          backgroundImage: _photoBytes != null
                              ? MemoryImage(_photoBytes!)
                              : null,
                          child: _photoBytes == null
                              ? Text(
                                  name.isNotEmpty
                                      ? name[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.primaryGreen),
                                )
                              : null,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(name,
                                        style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textPrimary),
                                        overflow: TextOverflow.ellipsis),
                                  ),
                                  if (role == 'admin') ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.accentOrange,
                                        borderRadius:
                                            BorderRadius.circular(6),
                                      ),
                                      child: const Text('ADMIN',
                                          style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800)),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(email,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textSecondary),
                                  overflow: TextOverflow.ellipsis),
                              if (phone.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    const Icon(Icons.phone_rounded,
                                        size: 13,
                                        color: AppColors.textSecondary),
                                    const SizedBox(width: 4),
                                    Text(phone,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            color: AppColors.textSecondary)),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => _editProfile(name, phone),
                          tooltip: 'Modifier le profil',
                          icon: const Icon(Icons.edit_rounded,
                              color: AppColors.primaryGreen, size: 21),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── Quota annonces gratuites ─────────────
                  if (role != 'admin') ...[
                    _quotaCard(),
                    const SizedBox(height: 20),
                  ] else
                    const SizedBox(height: 6),

                  // ── Menu ─────────────────────────────────────
                  if (role == 'admin')
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [
                          AppColors.primaryGreen,
                          AppColors.lightGreen
                        ]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ListTile(
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const AdminDashboardScreen())),
                        leading: const Icon(
                            Icons.admin_panel_settings_rounded,
                            color: Colors.white),
                        title: const Text('Administration',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 15)),
                        subtitle: const Text(
                            'Annonces, paiements, paramètres',
                            style: TextStyle(
                                color: Colors.white70, fontSize: 11.5)),
                        trailing: const Icon(Icons.chevron_right_rounded,
                            color: Colors.white),
                      ),
                    ),
                  _MenuTile(
                      icon: Icons.edit_outlined,
                      label: 'Modifier le profil',
                      onTap: () => _editProfile(name, phone)),
                  if (role != 'admin') ...[
                    _MenuTile(
                        icon: Icons.list_alt_rounded,
                        label: 'Mes annonces',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const MyAdsScreen()))),
                    _MenuTile(
                        icon: Icons.favorite_border_rounded,
                        label: 'Mes favoris',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const FavoritesScreen()))),
                    _MenuTile(
                        icon: Icons.verified_outlined,
                        label: _certStatus == CertStatus.certified
                            ? 'Certification — Certifié'
                            : _certStatus == CertStatus.reviewing
                                ? 'Certification — En validation'
                                : 'Demander la certification',
                        onTap: () async {
                          await Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      const CertificationScreen()));
                          _load();
                        }),
                  ],
                  _MenuTile(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: 'Messages',
                      onTap: () => _soon(context)),
                  _MenuTile(
                      icon: Icons.settings_outlined,
                      label: 'Paramètres',
                      onTap: () => _soon(context)),
                  const SizedBox(height: 24),

                  // ── Déconnexion ──────────────────────────────
                  SizedBox(
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await AuthService.instance.signOut();
                        if (context.mounted) {
                          Navigator.of(context).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Vous êtes déconnecté.')),
                          );
                        }
                      },
                      icon: const Icon(Icons.logout_rounded, size: 19),
                      label: const Text('Se déconnecter',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _quotaCard() {
    final remaining =
        (_freeQuota - _usedThisMonth).clamp(0, _freeQuota);
    final ratio =
        _freeQuota == 0 ? 1.0 : (_usedThisMonth / _freeQuota).clamp(0.0, 1.0);
    final exhausted = remaining == 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: exhausted
                ? AppColors.accentOrange.withValues(alpha: 0.4)
                : AppColors.primaryGreen.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (exhausted
                          ? AppColors.accentOrange
                          : AppColors.primaryGreen)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.card_giftcard_rounded,
                    size: 20,
                    color: exhausted
                        ? AppColors.accentOrange
                        : AppColors.primaryGreen),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Annonces gratuites ce mois',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary)),
              ),
              Text('$remaining / $_freeQuota',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: exhausted
                          ? AppColors.accentOrange
                          : AppColors.primaryGreen)),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor:
                  AppColors.primaryGreen.withValues(alpha: 0.1),
              valueColor: AlwaysStoppedAnimation(exhausted
                  ? AppColors.accentOrange
                  : AppColors.primaryGreen),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            exhausted
                ? 'Quota épuisé : vos prochaines annonces de ce mois seront payantes (Mobile Money).'
                : 'Il vous reste $remaining annonce${remaining > 1 ? 's' : ''} gratuite${remaining > 1 ? 's' : ''} ce mois-ci.',
            style: TextStyle(
                fontSize: 12,
                color: exhausted
                    ? AppColors.accentOrange
                    : AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Future<void> _editProfile(String name, String phone) async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
            initialName: name,
            initialPhone: phone,
            initialPhoto: _profile?['photo'] as String? ?? ''),
      ),
    );
    if (updated == true) _load();
  }

  void _soon(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Bientôt disponible !')),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _MenuTile(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: AppColors.primaryGreen, size: 22),
        title: Text(label,
            style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary)),
        trailing: const Icon(Icons.chevron_right_rounded,
            color: AppColors.textLight),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

/// Widget utilitaire : si connecté → AccountScreen, sinon rien (le sheet gère).
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService.instance.authState,
      builder: (context, snap) {
        if (snap.hasData) return const AccountScreen();
        return const SizedBox.shrink();
      },
    );
  }
}
