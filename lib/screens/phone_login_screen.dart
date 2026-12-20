import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Écran d'authentification Tic-Tac.
///
/// - **Se connecter** : numéro de téléphone + mot de passe.
/// - **Créer un compte** : nom, numéro, mot de passe, puis vérification
///   du numéro par code WhatsApp (OTP).
/// - **Mot de passe oublié** : numéro, code WhatsApp, nouveau mot de passe.
/// - [linkMode] : associe un numéro à un ancien compte e-mail connecté.
///
/// Renvoie `true` via Navigator.pop quand l'utilisateur est connecté.
class PhoneLoginScreen extends StatefulWidget {
  final bool linkMode;
  const PhoneLoginScreen({super.key, this.linkMode = false});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

enum _Mode { login, signup, reset, link }

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _pass2Ctrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  late _Mode _mode = widget.linkMode ? _Mode.link : _Mode.login;
  bool _codeStep = false; // étape de saisie du code WhatsApp
  bool _newPassStep = false; // mot de passe oublié : numéro vérifié
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_nameCtrl, _phoneCtrl, _passCtrl, _pass2Ctrl, _codeCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setMode(_Mode m) => setState(() {
        _mode = m;
        _codeStep = false;
        _newPassStep = false;
        _error = null;
        _codeCtrl.clear();
      });

  void _fail(String msg) => setState(() {
        _busy = false;
        _error = msg;
      });

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _resendIn = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  // ── Validation du formulaire ─────────────────────────────────
  String? _validate() {
    if (_fullPhone.replaceAll(RegExp(r'\D'), '').length < 12) {
      return 'Entrez un numéro valide (9 chiffres, ex : 812345678).';
    }
    if (_mode == _Mode.signup && _nameCtrl.text.trim().length < 2) {
      return 'Entrez votre nom complet.';
    }
    if (_mode == _Mode.login && _passCtrl.text.isEmpty) {
      return 'Entrez votre mot de passe.';
    }
    if (_mode == _Mode.signup) return _validatePasswords();
    return null;
  }

  String? _validatePasswords() {
    if (_passCtrl.text.length < 6) {
      return 'Mot de passe : 6 caractères minimum.';
    }
    if (_passCtrl.text != _pass2Ctrl.text) {
      return 'Les mots de passe ne correspondent pas.';
    }
    return null;
  }

  Future<void> _submitForm() async {
    final err = _validate();
    if (err != null) return setState(() => _error = err);
    setState(() {
      _busy = true;
      _error = null;
    });
    if (_mode == _Mode.login) {
      final e = await AuthService.instance
          .signInWithPhonePassword(_fullPhone, _passCtrl.text);
      if (!mounted) return;
      if (e != null) return _fail(e);
      Navigator.of(context).pop(true);
      return;
    }
    await _sendCode();
  }

  OtpPurpose get _purpose => switch (_mode) {
        _Mode.signup => OtpPurpose.signup,
        _Mode.reset => OtpPurpose.reset,
        _ => OtpPurpose.link,
      };

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthService.instance.sendCode(_fullPhone, _purpose);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _codeStep = true;
      });
      _startResendTimer();
    } on PhoneAuthError catch (e) {
      if (mounted) _fail(e.message);
    }
  }

  Future<void> _verifyCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await AuthService.instance.verifyCode(
      _fullPhone,
      _codeCtrl.text,
      _purpose,
      name: _mode == _Mode.signup ? _nameCtrl.text : null,
      password: _mode == _Mode.signup ? _passCtrl.text : null,
    );
    if (!mounted) return;
    if (err != null) {
      // Compte déjà existant / introuvable : retour au formulaire.
      if (err.contains('compte')) {
        setState(() {
          _codeStep = false;
          _codeCtrl.clear();
        });
      }
      return _fail(err);
    }
    if (_mode == _Mode.reset) {
      // Numéro vérifié : on demande maintenant le nouveau mot de passe.
      _timer?.cancel();
      _passCtrl.clear();
      _pass2Ctrl.clear();
      setState(() {
        _busy = false;
        _codeStep = false;
        _newPassStep = true;
      });
      return;
    }
    Navigator.of(context).pop(true);
    if (_mode == _Mode.signup) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_mode == _Mode.signup
            ? 'Bienvenue sur Tic-Tac ! Votre compte est créé.'
            : 'Mot de passe modifié. Vous êtes connecté.'),
        backgroundColor: AppColors.primaryGreen,
      ));
    }
  }

  /// Mot de passe oublié, dernière étape : enregistre le nouveau mot de passe.
  Future<void> _submitNewPassword() async {
    final v = _validatePasswords();
    if (v != null) return setState(() => _error = v);
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await AuthService.instance
        .completePasswordReset(_fullPhone, _passCtrl.text);
    if (!mounted) return;
    if (err != null) {
      if (err.startsWith('Mot de passe modifié')) {
        _setMode(_Mode.login); // connexion auto refusée : connexion manuelle
        _passCtrl.clear();
        _pass2Ctrl.clear();
      } else if (err.startsWith('Vérification expirée')) {
        _setMode(_Mode.reset); // ticket expiré : on recommence
      }
      return _fail(err);
    }
    Navigator.of(context).pop(true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Mot de passe modifié. Vous êtes connecté.'),
      backgroundColor: AppColors.primaryGreen,
    ));
  }

  // ── Interface ────────────────────────────────────────────────
  String get _title => switch (_mode) {
        _Mode.login => 'Connexion',
        _Mode.signup => 'Créer un compte',
        _Mode.reset => 'Mot de passe oublié',
        _Mode.link => 'Associer mon numéro',
      };

  String get _subtitle {
    if (_codeStep) {
      return 'Entrez le code à 6 chiffres envoyé sur WhatsApp au\n'
          '${AuthService.normalizePhone(_fullPhone)}';
    }
    return switch (_mode) {
      _Mode.login => 'Connectez-vous avec votre numéro et votre mot de passe.',
      _Mode.signup =>
        'Créez votre compte : votre numéro sera vérifié par WhatsApp.',
      _Mode.reset => _newPassStep
          ? 'Numéro vérifié. Choisissez votre nouveau mot de passe.'
          : 'Entrez votre numéro : vous recevrez un code de vérification '
              'sur WhatsApp.',
      _Mode.link =>
        'Associez votre numéro pour vous connecter par téléphone à l\'avenir.',
    };
  }

  String get _cta {
    if (_codeStep) return 'Valider le code';
    if (_newPassStep) return 'Enregistrer le mot de passe';
    return switch (_mode) {
      _Mode.login => 'Se connecter',
      _Mode.signup => 'Créer mon compte',
      _Mode.reset => 'Recevoir le code sur WhatsApp',
      _Mode.link => 'Recevoir le code sur WhatsApp',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Text(_title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Logo(),
              const SizedBox(height: 16),
              if (!widget.linkMode && !_codeStep && _mode != _Mode.reset)
                _tabs(),
              const SizedBox(height: 14),
              Text(_subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13.5,
                      height: 1.4)),
              const SizedBox(height: 22),
              if (_codeStep)
                ..._codeFields()
              else if (_newPassStep)
                ..._newPassFields()
              else
                ..._formFields(),
              if (_error != null) _errorBox(_error!),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _busy
                      ? null
                      : (_codeStep
                          ? _verifyCode
                          : (_newPassStep ? _submitNewPassword : _submitForm)),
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
                      : Text(_cta,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
              ..._footer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs() => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          _tab('Se connecter', _Mode.login),
          _tab('Créer un compte', _Mode.signup),
        ]),
      );

  Widget _tab(String label, _Mode m) {
    final sel = _mode == m;
    return Expanded(
      child: GestureDetector(
        onTap: _busy ? null : () => _setMode(m),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: sel ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: sel
                ? [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 6)
                  ]
                : null,
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color:
                      sel ? AppColors.primaryGreen : AppColors.textSecondary)),
        ),
      ),
    );
  }

  /// Numéro complet au format international : indicatif fixe + saisie locale.
  String get _fullPhone =>
      '+243${_phoneCtrl.text.replaceAll(RegExp(r'\D'), '')}';

  List<Widget> _formFields() => [
        if (_mode == _Mode.signup) ...[
          const _Label('Nom complet'),
          TextField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: _dec('', Icons.person_outline),
          ),
          const SizedBox(height: 14),
        ],
        const _Label('Numéro de téléphone (WhatsApp)'),
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            _LocalPhoneFormatter(),
          ],
          decoration: _dec('', Icons.phone_outlined).copyWith(
            prefixIcon: const _PhonePrefix(),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 0, minHeight: 0),
            helperText: _mode == _Mode.signup
                ? 'Ce numéro servira aussi de contact WhatsApp sur vos annonces.'
                : null,
            helperMaxLines: 2,
          ),
        ),
        if (_mode == _Mode.login || _mode == _Mode.signup) ...[
          const SizedBox(height: 14),
          const _Label('Mot de passe'),
          TextField(
            controller: _passCtrl,
            obscureText: _obscure,
            onSubmitted: (_) => _mode == _Mode.login ? _submitForm() : null,
            decoration: _dec('', Icons.lock_outline).copyWith(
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
        ],
        if (_mode == _Mode.signup) ...[
          const SizedBox(height: 14),
          const _Label('Confirmer le mot de passe'),
          TextField(
            controller: _pass2Ctrl,
            obscureText: _obscure,
            decoration: _dec('', Icons.lock_outline),
          ),
        ],
        if (_mode == _Mode.login)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _busy ? null : () => _setMode(_Mode.reset),
              child: const Text('Mot de passe oublié ?',
                  style: TextStyle(
                      color: AppColors.primaryGreen,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ),
          )
        else
          const SizedBox(height: 18),
      ];

  List<Widget> _newPassFields() => [
        const _Label('Nouveau mot de passe'),
        TextField(
          controller: _passCtrl,
          obscureText: _obscure,
          autofocus: true,
          decoration: _dec('', Icons.lock_outline).copyWith(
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
        const _Label('Confirmer le mot de passe'),
        TextField(
          controller: _pass2Ctrl,
          obscureText: _obscure,
          onSubmitted: (_) => _busy ? null : _submitNewPassword(),
          decoration: _dec('', Icons.lock_outline),
        ),
        const SizedBox(height: 18),
      ];

  List<Widget> _codeFields() => [
        const _Label('Code reçu sur WhatsApp'),
        TextField(
          controller: _codeCtrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          maxLength: 6,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) {
            if (v.length == 6 && !_busy) _verifyCode();
          },
          style: const TextStyle(
              fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.w800),
          decoration:
              _dec('••••••', Icons.chat_outlined).copyWith(counterText: ''),
        ),
        const SizedBox(height: 18),
      ];

  List<Widget> _footer() {
    if (_codeStep) {
      return [
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _codeStep = false;
                        _codeCtrl.clear();
                        _error = null;
                      }),
              child: const Text('Modifier le numéro'),
            ),
            TextButton(
              onPressed: _busy || _resendIn > 0 ? null : _sendCode,
              child: Text(_resendIn > 0
                  ? 'Renvoyer ($_resendIn s)'
                  : 'Renvoyer le code'),
            ),
          ],
        ),
      ];
    }
    return [
      if (_mode == _Mode.reset)
        Center(
          child: TextButton(
            onPressed: _busy ? null : () => _setMode(_Mode.login),
            child: const Text('Retour à la connexion'),
          ),
        ),
      if (_mode == _Mode.login) ...[
        const SizedBox(height: 18),
        Center(
          child: TextButton.icon(
            onPressed: _busy ? null : _openEmailLogin,
            icon: const Icon(Icons.admin_panel_settings_outlined,
                size: 18, color: AppColors.primaryGreen),
            label: const Text('Portail Admin',
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: AppColors.primaryGreen)),
            style: TextButton.styleFrom(
              padding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    ];
  }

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

  /// Connexion e-mail pour les comptes créés avant le passage au téléphone.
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
                'vous connecter par WhatsApp à l\'avenir.',
                style:
                    TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: _PhoneLoginScreenState._dec('', Icons.email_outlined),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passCtrl,
              obscureText: _obscure,
              onSubmitted: (_) => _submit(),
              decoration:
                  _PhoneLoginScreenState._dec('', Icons.lock_outline).copyWith(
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

/// Indicatif pays fixe affiché à gauche du champ téléphone.
class _PhonePrefix extends StatelessWidget {
  const _PhonePrefix();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 14),
        const Icon(Icons.phone_outlined, size: 20, color: AppColors.textLight),
        const SizedBox(width: 8),
        const Text('+243',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary)),
        const SizedBox(width: 8),
        Container(width: 1, height: 22, color: AppColors.divider),
        const SizedBox(width: 10),
      ],
    );
  }
}

/// Normalise la saisie locale d'un numéro RDC :
/// supprime tout zéro initial (081… -> 81…) et limite à 9 chiffres.
class _LocalPhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    // Retire un indicatif saisi ou collé par l'utilisateur.
    if (digits.startsWith('243')) digits = digits.substring(3);
    // Supprime systématiquement les zéros de tête.
    digits = digits.replaceFirst(RegExp(r'^0+'), '');
    if (digits.length > 9) digits = digits.substring(0, 9);
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}
