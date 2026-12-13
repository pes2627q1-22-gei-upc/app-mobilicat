import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/validators/account_validators.dart';
import 'package:app_mobilicat/features/auth/view/forgot_password_screen.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/auth/widgets/auth_form.dart';
import 'package:flutter/material.dart';

/// Pantalla per triar una contrasenya. Té dos usos:
///
/// - [SetPasswordScreen.reset]: l'obre l'enllaç del correu de recuperació.
///   En acabar, porta a l'inici de sessió.
/// - [SetPasswordScreen.afterGoogle]: un compte de Google que encara no en té
///   cap. És obligatòria: la sessió s'inicia en desar-la, i la pantalla es
///   tanca amb `true`. Si l'usuari torna enrere, no ha entrat.
class SetPasswordScreen extends StatefulWidget {
  const SetPasswordScreen.reset({
    required String token,
    this.service,
    super.key,
  }) : _resetToken = token,
       _googleTokens = null;

  const SetPasswordScreen.afterGoogle({
    required SessionTokens tokens,
    this.service,
    super.key,
  }) : _resetToken = null,
       _googleTokens = tokens;

  /// El token de l'enllaç; buit si l'enllaç no en porta.
  final String? _resetToken;

  /// Els tokens que ha donat `POST /auth/google`, encara sense desar.
  final SessionTokens? _googleTokens;

  /// Per defecte, la pantalla en crea un de propi.
  final AuthApiService? service;

  @override
  State<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends State<SetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  late final AuthApiService _service = widget.service ?? AuthApiService();

  bool _isLoading = false;
  bool _obscure = true;

  /// L'enllaç del correu ja no serveix: cal demanar-ne un altre.
  late bool _linkExpired = widget._resetToken?.isEmpty ?? false;

  bool get _isReset => widget._resetToken != null;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final password = _passwordController.text;
    try {
      if (widget._googleTokens case final tokens?) {
        await _service.createPassword(tokens: tokens, password: password);
        if (mounted) Navigator.pop(context, true);
      } else {
        await _service.resetPassword(
          token: widget._resetToken!,
          password: password,
        );
        if (mounted) _goToLogin();
      }
    } on ResetLinkExpiredException {
      if (mounted) setState(() => _linkExpired = true);
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goToLogin() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr('Contrasenya canviada. Ja pots iniciar sessió.')),
        backgroundColor: Colors.green,
      ),
    );
    _replaceWith(const LoginScreen());
  }

  void _replaceWith(Widget screen) {
    Navigator.pushReplacement<void, void>(
      context,
      MaterialPageRoute<void>(
        // A la web, treu de l'adreça l'enllaç amb el token ja gastat
        settings: const RouteSettings(name: Navigator.defaultRouteName),
        builder: (_) => screen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        backgroundColor: AppTheme.screenOf(context),
        elevation: 0,
        iconTheme: IconThemeData(color: AppTheme.primaryOf(context)),
        title: Text(
          tr('Contrasenya'),
          style: TextStyle(
            color: AppTheme.primaryOf(context),
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: _linkExpired ? _buildExpired() : _buildForm(),
        ),
      ),
    );
  }

  Widget _buildExpired() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuthHeading(
          title: tr('Aquest enllaç ja no serveix'),
          message: tr(
            'Els enllaços caduquen al cap d’1 hora i només es poden fer '
            'servir una vegada. Demana’n un altre per canviar la contrasenya.',
          ),
        ),
        const SizedBox(height: 32),
        AuthSubmitButton(
          label: tr('Demana un altre enllaç'),
          onPressed: () => _replaceWith(const ForgotPasswordScreen()),
        ),
      ],
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthHeading(
            title: _isReset
                ? tr('Tria una contrasenya nova')
                : tr('Crea una contrasenya'),
            message: _isReset
                ? tr(
                    'En desar-la es tancarà la sessió a tots els teus '
                    'dispositius.',
                  )
                : tr(
                    'És l’últim pas per entrar. Amb la contrasenya també '
                    'podràs iniciar sessió amb el teu correu, sense Google.',
                  ),
          ),
          const SizedBox(height: 32),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscure,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: tr('Contrasenya nova'),
              helperText: tr('Mínim 8 caràcters'),
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _obscure
                    ? tr('Mostra la contrasenya')
                    : tr('Amaga la contrasenya'),
                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            validator: validateNewPassword,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmController,
            obscureText: _obscure,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: _isLoading ? null : (_) => unawaited(_submit()),
            decoration: InputDecoration(
              labelText: tr('Confirma la contrasenya'),
              prefixIcon: const Icon(Icons.lock_reset_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            validator: (value) => value == _passwordController.text
                ? null
                : tr('Les contrasenyes no coincideixen'),
          ),
          const SizedBox(height: 32),
          AuthSubmitButton(
            label: tr('Desa la contrasenya'),
            isLoading: _isLoading,
            onPressed: () => unawaited(_submit()),
          ),
        ],
      ),
    );
  }
}
