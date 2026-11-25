import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/google_auth.dart';
import 'package:app_mobilicat/features/auth/widgets/google_sign_in_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nicknameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final AuthApiService _authApiService = AuthApiService();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  StreamSubscription<GoogleSignInAccount>? _googleWebAccounts;

  @override
  void initState() {
    super.initState();
    // A la web, el compte arriba del botó de Google
    if (kIsWeb) {
      _googleWebAccounts = GoogleAuth.webAccounts.listen(
        (account) =>
            unawaited(_handleGoogleAuth(() => GoogleAuth.idTokenOf(account))),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_googleWebAccounts?.cancel());
    _nicknameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _authApiService.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      await _authApiService.register(
        nickname: _nicknameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Compte creat i sessió iniciada correctament!')),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } on Exception catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Inicia la sessió amb l'ID token de Google que dona [getIdToken] (null si
  /// l'usuari cancel·la). Un compte nou de Google es crea en aquest moment.
  Future<void> _handleGoogleAuth(Future<String?> Function() getIdToken) async {
    setState(() => _isLoading = true);

    try {
      final idToken = await getIdToken();
      if (idToken == null) return;

      await _authApiService.loginWithGoogle(idToken: idToken);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Sessió iniciada amb Google correctament!')),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } on Exception catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        backgroundColor: AppTheme.screenOf(context),
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFF1E244B)),
        title: Text(
          tr('Crear un compte'),
          style: TextStyle(
            color: AppTheme.navyOf(context, const Color(0xFF1E244B)),
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Registra’t a MobiliCat'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navyOf(context, const Color(0xFF1E244B)),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'Crea el teu perfil per accedir a totes les '
                    'funcionalitats.',
                  ),
                  style: TextStyle(color: Colors.grey[600], fontSize: 14),
                ),
                const SizedBox(height: 24),

                // Nickname: 3-30 caràcters.
                TextFormField(
                  controller: _nicknameController,
                  decoration: InputDecoration(
                    labelText: tr('Nom d’usuari (Nickname)'),
                    helperText: tr(
                      'De 3 a 30 caràcters (lletres, números, punts o _)',
                    ),
                    prefixIcon: const Icon(Icons.alternate_email),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return tr('Introdueix un nickname');
                    }

                    final regex = RegExp(r'^[A-Za-z0-9_.]{3,30}$');

                    if (!regex.hasMatch(value)) {
                      return tr('Format invàlid (3-30 caràcters permesos)');
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Correu electrònic.
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: tr('Correu electrònic'),
                    prefixIcon: const Icon(Icons.email_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return tr('Introdueix el teu correu');
                    }

                    if (!value.contains('@') || !value.contains('.')) {
                      return tr('Introdueix un correu vàlid');
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Contrasenya.
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: tr('Contrasenya'),
                    helperText: tr('Mínim 8 caràcters'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.length < 8) {
                      return tr('La contrasenya ha de tenir mínim 8 caràcters');
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Confirmació de contrasenya.
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  decoration: InputDecoration(
                    labelText: tr('Confirma la contrasenya'),
                    prefixIcon: const Icon(Icons.lock_reset_outlined),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscureConfirmPassword = !_obscureConfirmPassword;
                        });
                      },
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value != _passwordController.text) {
                      return tr('Les contrasenyes no coincideixen');
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 32),

                // Botó de registre.
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2B3A67),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      elevation: 2,
                    ),
                    onPressed: _isLoading ? null : _handleRegister,
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Text(
                            tr('Registrar-se'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 16),

                // Separador i botó de Google.
                Row(
                  children: [
                    Expanded(child: Divider(color: Colors.grey.shade300)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        tr('o bé'),
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: Colors.grey.shade300)),
                  ],
                ),
                const SizedBox(height: 16),
                GoogleSignInButton(
                  label: tr('Registra’t amb Google'),
                  isLoading: _isLoading,
                  onPressed: () =>
                      unawaited(_handleGoogleAuth(GoogleAuth.signIn)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
