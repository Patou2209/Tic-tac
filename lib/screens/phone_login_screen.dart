import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Connexion / inscription par numéro de téléphone (code SMS).
///
/// Étapes : numéro → code SMS → nom (uniquement pour un nouveau compte).
/// Avec [linkMode], le numéro est associé au compte déjà connecté
/// (anciens comptes e-mail) au lieu d'ouvrir une nouvelle session.
///
/// Renvoie `true` via Navigator.pop quand la connexion a abouti.
class PhoneLoginScreen extends StatefulWidget {
  final bool linkMode;
  const PhoneLoginScreen({super.key, this.linkMode = false});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

enum _Step { phone, code, name }

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _phoneCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  _Step _step = _Step.phone;
  bool _busy = false;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    AuthService.instance.autoVerified.value = false;
    AuthService.instance.autoVerified.addListener(_onAutoVerified);
  }

  @override
  void dispose() {
    AuthService.instance.autoVerified.removeListener(_onAutoVerified);
    _timer?.cancel();
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  // Android peut valider le SMS tout seul pendant l'étape "code".
  void _onAutoVerified() {
    if (AuthService.instance.autoVerified.value &&
        mounted &&
        _step == _Step.code) {
      _afterSignedIn();
    }
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _resendIn = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _sendCode({bool resend = false}) async {
    final raw = _phoneCtrl.text.trim();
    if (raw.replaceAll(RegExp(r'\D'), '').length < 9) {
      setState(() => _error = 'Entrez un numéro valide (ex : 0812345678).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final step = await AuthService.instance
          .sendCode(raw, link: widget.linkMode, resend: resend);
      if (!mounted) return;
      if (step == PhoneAuthStep.done) {
        await _afterSignedIn();
        return;
      }
      setState(() {
        _busy = false;
        _step = _Step.code;
      });
      _startResendTimer();
    } on PhoneAuthError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await AuthService.instance
        .verifyCode(_codeCtrl.text, link: widget.linkMode);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    await _afterSignedIn();
  }

  bool _finishing = false;

  Future<void> _afterSignedIn() async {
    if (_finishing) return;
    _finishing = true;
    if (widget.linkMode) {
      if (!mounted) return;
      Navigator.of(context).pop(true);
      return;
    }
    final needsProfile = await AuthService.instance.needsProfile();
    if (!mounted) return;
    if (needsProfile) {
      _finishing = false;
      setState(() {
        _busy = false;
        _error = null;
        _step = _Step.name;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _saveName() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await AuthService.instance.completeProfile(_nameCtrl.text);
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
        content: Row(children: [
          Icon(Icons.celebration_rounded, color: Colors.white, size: 18),
          SizedBox(width: 8),
          Expanded(child: Text('Bienvenue sur Tic-Tac ! Votre compte est créé.')),
        ]),
        backgroundColor: AppColors.primaryGreen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Un nouveau compte doit renseigner son nom avant de quitter.
      canPop: _step != _Step.name,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          automaticallyImplyLeading: _step != _Step.name,
          title: Text(
              widget.linkMode ? 'Associer mon numéro' : 'Connexion',
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          centerTitle: true,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Logo(),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    switch (_step) {
                      _Step.phone => widget.linkMode
                          ? 'Associez votre numéro pour vous connecter\npar téléphone à l\'avenir.'
                          : 'Connectez-vous ou créez votre compte\navec votre numéro de téléphone.',
                      _Step.code =>
                        'Entrez le code à 6 chiffres envoyé par SMS au\n${AuthService.normalizePhone(_phoneCtrl.text)}',
                      _Step.name => 'Dernière étape : comment vous appelez-vous ?',
                    },
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                        height: 1.4),
                  ),
                ),
                const SizedBox(height: 28),
                ...switch (_step) {
                  _Step.phone => _phoneStep(),
                  _Step.code => _codeStep(),
                  _Step.name => _nameStep(),
                },
                if (_error != null) _errorBox(_error!),
                const SizedBox(height: 4),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _busy
                        ? null
                        : switch (_step) {
                            _Step.phone => () => _sendCode(),
                            _Step.code => _verify,
                            _Step.name => _saveName,
                          },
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
                        : Text(
                            switch (_step) {
                              _Step.phone => 'Recevoir le code par SMS',
                              _Step.code => 'Valider le code',
                              _Step.name => 'Terminer l\'inscription',
                            },
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
                if (_step == _Step.code) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _step = _Step.phone;
                                  _codeCtrl.clear();
                                  _error = null;
                                }),
                        child: const Text('Changer de numéro'),
                      ),
                      TextButton(
                        onPressed: _busy || _resendIn > 0
                            ? null
                            : () => _sendCode(resend: true),
                        child: Text(_resendIn > 0
                            ? 'Renvoyer ($_resendIn s)'
                            : 'Renvoyer le code'),
                      ),
                    ],
                  ),
                ],
                if (_step == _Step.phone && !widget.linkMode) ...[
                  const SizedBox(height: 22),
                  Center(
                    child: TextButton(
                      onPressed: _busy ? null : _openEmailLogin,
                      child: const Text(
                          'Ancien compte avec e-mail ? Se connecter',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                              decoration: TextDecoration.underline)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _phoneStep() => [
        const _Label('Numéro de téléphone (WhatsApp)'),
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          autofocus: true,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d+ ]')),
          ],
          onSubmitted: (_) => _sendCode(),
          decoration: _dec('0812345678', Icons.phone_outlined).copyWith(
            helperText:
                'Ce numéro servira aussi de contact WhatsApp sur vos annonces.',
            helperMaxLines: 2,
          ),
        ),
        const SizedBox(height: 18),
      ];

  List<Widget> _codeStep() => [
        const _Label('Code reçu par SMS'),
        TextField(
          controller: _codeCtrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          maxLength: 6,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) {
            if (v.length == 6 && !_busy) _verify();
          },
          style: const TextStyle(
              fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.w800),
          decoration: _dec('••••••', Icons.sms_outlined)
              .copyWith(counterText: ''),
        ),
        const SizedBox(height: 18),
      ];

  List<Widget> _nameStep() => [
        const _Label('Nom complet'),
        TextField(
          controller: _nameCtrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          onSubmitted: (_) => _saveName(),
          decoration: _dec('Jean Mukendi', Icons.person_outline),
        ),
        const SizedBox(height: 18),
      ];

  Widget _errorBox(String msg) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          const Icon(Icons.error_outline_rounded, size: 17, color: Colors.red),
          const SizedBox(width: 8),
          Expanded(
              child: Text(msg,
                  style: const TextStyle(fontSize: 12.5, color: Colors.red))),
        ]),
      );

  /// Connexion e-mail pour les comptes créés avant le passage au
  /// téléphone. Une fois connecté, l'utilisateur est invité à associer
  /// son numéro (écran Mon compte).
  Future<void> _openEmailLogin() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _EmailLoginSheet(),
    );
    if (ok == true && mounted) Navigator.of(context).pop(true);
  }

  static InputDecoration _dec(String hint, IconData icon) => InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, size: 20, color: AppColors.textLight),
        helperStyle: const TextStyle(fontSize: 11, color: AppColors.textLight),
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
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      );
}

class _EmailLoginSheet extends StatefulWidget {
  const _EmailLoginSheet();

  @override
  State<_EmailLoginSheet> createState() => _EmailLoginSheetState();
}

class _EmailLoginSheetState extends State<_EmailLoginSheet> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_emailCtrl.text.trim().isEmpty || _passCtrl.text.isEmpty) {
      setState(() => _error = 'Veuillez remplir tous les champs.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await AuthService.instance
        .signInWithEmail(_emailCtrl.text, _passCtrl.text);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.fromLTRB(
          22, 16, 22, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Ancien compte e-mail',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
                'Après connexion, associez votre numéro de téléphone pour '
                'vous connecter par SMS à l\'avenir.',
                style:
                    TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: _PhoneLoginScreenState._dec(
                  'votre@email.com', Icons.email_outlined),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passCtrl,
              obscureText: _obscure,
              onSubmitted: (_) => _submit(),
              decoration: _PhoneLoginScreenState._dec(
                      'Mot de passe', Icons.lock_outline)
                  .copyWith(
                suffixIcon: IconButton(
                  icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: AppColors.textLight),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!,
                    style: const TextStyle(fontSize: 12.5, color: Colors.red)),
              ),
            SizedBox(
              height: 50,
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
                    : const Text('Se connecter',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary)),
      );
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => Center(
        child: RichText(
          text: const TextSpan(children: [
            TextSpan(
                text: 'Tic',
                style: TextStyle(
                    color: AppColors.primaryGreen,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5)),
            TextSpan(
                text: '•',
                style: TextStyle(
                    color: AppColors.accentOrange,
                    fontSize: 32,
                    fontWeight: FontWeight.w900)),
            TextSpan(
                text: 'Tac',
                style: TextStyle(
                    color: AppColors.primaryGreen,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5)),
          ]),
        ),
      );
}
