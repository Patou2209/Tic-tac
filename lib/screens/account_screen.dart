import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/quota_service.dart';
import '../services/wallet_service.dart';
import 'wallet_screen.dart';
import '../theme/app_theme.dart';
import 'edit_profile_screen.dart';
import 'my_ads_screen.dart';
import 'favorites_screen.dart';
import 'admin_dashboard_screen.dart';
import 'phone_login_screen.dart';

/// Écran "Mon Compte" — affiché après connexion.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  Map<String, dynamic>? _profile;
  bool _loading = true;
  FreeAdsQuota? _quota;

  /// Solde du portefeuille, en dollars.
  double _solde = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await AuthService.instance.fetchProfile();
    final isAdmin = (p?['role'] as String?) == 'admin';
    // Quota d'annonces gratuites de la période en cours
    FreeAdsQuota? quota;
    double solde = 0;
    if (!isAdmin) {
      try {
        quota = await QuotaService.instance.status();
      } catch (_) {}
      try {
        solde = await WalletService.instance.balance();
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _profile = p;
        _quota = quota;
        _solde = solde;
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
    final rawName = _profile?['name'] as String? ?? user?.displayName ?? '';
    // Jamais l'identifiant technique en guise de nom : on retombe sur
    // un libellé neutre si le profil n'a pas encore de nom renseigné.
    final name = rawName.trim().isNotEmpty ? rawName : 'Utilisateur';
    // L'e-mail technique (<numero>@tel.tictac.app) sert uniquement
    // d'identifiant interne : il ne doit jamais etre montre a l'utilisateur.
    final rawEmail = user?.email ?? '';
    final email = rawEmail.endsWith('@tel.tictac.app') ? '' : rawEmail;
    final role = _profile?['role'] as String? ?? 'user';
    final phone = _profile?['phone'] as String? ?? user?.phoneNumber ?? '';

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
                              if (email.isNotEmpty)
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

                  // ── Ancien compte e-mail : associer le numéro ──
                  if (!AuthService.instance.hasPhoneLogin) ...[
                    _linkPhoneCard(),
                    const SizedBox(height: 14),
                  ],

                  // ── Quota annonces gratuites ─────────────
                  if (role != 'admin') ...[
                    _walletCard(),
                    const SizedBox(height: 14),
                  ],
                  if (role != 'admin' && _quota != null) ...[
                    _quotaCard(_quota!),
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
                            'Annonces, publicités, paramètres',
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
                  ],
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

  Widget _linkPhoneCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.accentOrange.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: AppColors.accentOrange.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.phonelink_lock_rounded,
                color: AppColors.accentOrange, size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text('Connexion par téléphone',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 6),
          const Text(
              'La connexion se fait désormais avec votre numéro de '
              'téléphone. Associez-le à ce compte pour conserver vos '
              'annonces et vous connecter avec votre numéro.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                final ok = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          const PhoneLoginScreen(linkMode: true)),
                );
                if (ok == true && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Numéro associé ! Vous pourrez désormais '
                        'vous connecter avec votre numéro.'),
                    backgroundColor: AppColors.primaryGreen,
                  ));
                  _load();
                }
              },
              icon: const Icon(Icons.phone_rounded, size: 18),
              label: const Text('Associer mon numéro'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentOrange,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Solde du portefeuille + accès à la recharge.
  Widget _walletCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.primaryGreen.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.account_balance_wallet_outlined,
                  color: AppColors.primaryGreen, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Solde disponible',
                      style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    '${_solde.toStringAsFixed(_solde % 1 == 0 ? 0 : 2)} \$',
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppColors.primaryGreen),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const WalletScreen(),
                ));
                if (mounted) _load();
              },
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: const Text('Recharger mon compte'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentOrange,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                textStyle: const TextStyle(
                    fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quotaCard(FreeAdsQuota q) {
    final allowance = q.allowance;
    final remaining = q.remaining;
    final ratio = allowance == 0 ? 1.0 : (q.used / allowance).clamp(0.0, 1.0);
    final exhausted = remaining == 0 && !q.promo;
    final renewal =
        '${q.periodEnd.day.toString().padLeft(2, '0')}/${q.periodEnd.month.toString().padLeft(2, '0')}/${q.periodEnd.year}';
    final String message;
    if (q.promo) {
      message = 'Publication illimitée en ce moment : publiez librement !';
    } else if (exhausted) {
      message = 'Quota gratuit atteint. Vous pouvez continuer à publier : '
          'les annonces sont payantes jusqu\'au $renewal.';
    } else {
      message = 'Il vous reste $remaining annonce${remaining > 1 ? 's' : ''} '
          'pour cette période. Nouveau quota le $renewal.';
    }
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
              Expanded(
                child: Text(
                    q.isWelcome
                        ? 'Annonces offertes (bienvenue)'
                        : 'Annonces gratuites',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary)),
              ),
              Text('$remaining / $allowance',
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
            message,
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
