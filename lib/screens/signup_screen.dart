import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import 'account_screen.dart';

/// Écran d'inscription — le téléphone renseigné servira de contact
/// WhatsApp pour toutes les annonces publiées.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _pass2Ctrl = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    _pass2Ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final pass = _passCtrl.text;
    final pass2 = _pass2Ctrl.text;

    if (name.isEmpty || email.isEmpty || phone.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Veuillez remplir tous les champs.');
      return;
    }
    if (!RegExp(r'^[\d+\s-]{8,}$').hasMatch(phone)) {
      setState(() => _error = 'Numéro de téléphone invalide (ex: 0812345678).');
      return;
    }
    if (pass.length < 6) {
      setState(() => _error = 'Mot de passe : 6 caractères minimum.');
      return;
    }
    if (pass != pass2) {
      setState(() => _error = 'Les mots de passe ne correspondent pas.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await AuthService.instance.signUp(name, email, phone, pass);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    // Succès → aller à Mon Compte
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AccountScreen()),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(children: [
          Icon(Icons.celebration_rounded, color: Colors.white, size: 18),
          SizedBox(width: 8),
          Expanded(
              child:
                  Text('Bienvenue sur Tic-Tac ! Votre compte est créé.')),
        ]),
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
        title: const Text('Créer un compte',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Logo
              Center(
                child: RichText(
                  text: const TextSpan(children: [
                    TextSpan(
                        text: 'Tic',
                        style: TextStyle(
                            color: AppColors.primaryGreen,
                            fontSize: 30,
                            fontWeight: FontWeight.w900)),
                    TextSpan(
                        text: '\u2022',
                        style: TextStyle(
                            color: AppColors.accentOrange,
                            fontSize: 32,
                            fontWeight: FontWeight.w900)),
                    TextSpan(
                        text: 'Tac',
                        style: TextStyle(
                            color: AppColors.primaryGreen,
                            fontSize: 30,
                            fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
              const SizedBox(height: 6),
              const Center(
                child: Text('Rejoignez la communauté RDC',
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 14)),
              ),
              const SizedBox(height: 26),

              _field('Nom complet', 'Jean Mukendi', Icons.person_outline,
                  _nameCtrl),
              const SizedBox(height: 14),
              _field('Adresse e-mail', 'votre@email.com',
                  Icons.email_outlined, _emailCtrl,
                  keyboard: TextInputType.emailAddress),
              const SizedBox(height: 14),
              _field('Téléphone (WhatsApp)', '0812345678',
                  Icons.phone_outlined, _phoneCtrl,
                  keyboard: TextInputType.phone,
                  helper:
                      'Ce numéro sera utilisé pour vous contacter sur vos annonces.'),
              const SizedBox(height: 14),
              _field('Mot de passe', '••••••••', Icons.lock_outlined,
                  _passCtrl,
                  obscure: _obscure,
                  suffix: IconButton(
                    icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                        color: AppColors.textLight),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )),
              const SizedBox(height: 14),
              _field('Confirmer le mot de passe', '••••••••',
                  Icons.lock_outlined, _pass2Ctrl,
                  obscure: _obscure),
              const SizedBox(height: 18),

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
                child: ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: Colors.white))
                      : const Text("S'inscrire gratuitement",
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Text.rich(
                    TextSpan(
                      text: 'Déjà un compte ? ',
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 13.5),
                      children: const [
                        TextSpan(
                            text: 'Se connecter',
                            style: TextStyle(
                                color: AppColors.primaryGreen,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(String label, String hint, IconData icon,
      TextEditingController ctrl,
      {bool obscure = false,
      TextInputType? keyboard,
      Widget? suffix,
      String? helper}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary)),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          obscureText: obscure,
          keyboardType: keyboard,
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            helperMaxLines: 2,
            helperStyle:
                const TextStyle(fontSize: 11, color: AppColors.textLight),
            prefixIcon: Icon(icon, size: 20, color: AppColors.textLight),
            suffixIcon: suffix,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.divider)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.divider)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                    color: AppColors.primaryGreen, width: 1.8)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
        ),
      ],
    );
  }
}
