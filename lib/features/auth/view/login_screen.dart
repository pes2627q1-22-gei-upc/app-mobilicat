import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/google_auth.dart';
import 'package:app_mobilicat/features/auth/view/forgot_password_screen.dart';
import 'package:app_mobilicat/features/auth/view/google_sign_in_flow.dart';
import 'package:app_mobilicat/features/auth/view/register_screen.dart';
import 'package:app_mobilicat/features/auth/widgets/google_sign_in_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();

  final AuthApiService _authApiService = AuthApiService();
  bool _isLoading = false;
  bool _obscurePassword = true;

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
    _identifierController.dispose();
    _passwordController.dispose();
    _authApiService.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      await _authApiService.login(
        identifier: _identifierController.text.trim(),
        password: _passwordController.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Sessió iniciada correctament!')),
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

  void _openForgotPassword() {
    final identifier = _identifierController.text.trim();
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ForgotPasswordScreen(
          // Pot ser un nickname, i l'enllaç s'envia a un correu
          initialEmail: identifier.contains('@') ? identifier : '',
        ),
      ),
    );
  }

  /// Inicia la sessió amb l'ID token de Google que dona [getIdToken] (null si
  /// l'usuari cancel·la).
  Future<void> _handleGoogleAuth(Future<String?> Function() getIdToken) async {
    setState(() => _isLoading = true);

    try {
      final idToken = await getIdToken();
      if (idToken == null) return;

      if (!mounted) return;
      final signedIn = await signInWithGoogle(
        context,
        _authApiService,
        idToken,
      );
      if (!signedIn || !mounted) return;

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
        iconTheme: IconThemeData(color: AppTheme.primaryOf(context)),
        title: Text(
          tr('Iniciar sessió'),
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
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Benvingut/da de nou'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryOf(context),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr('Introdueix el teu nickname o correu i la contrasenya.'),
                  style: TextStyle(
                    color: AppTheme.textSecondaryOf(context),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 32),

                TextFormField(
                  controller: _identifierController,
                  decoration: InputDecoration(
                    labelText: tr('Nickname o correu electrònic'),
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return tr('Introdueix el teu identificador');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: tr('Contrasenya'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return tr('Introdueix la contrasenya');
                    }
                    return null;
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _isLoading ? null : _openForgotPassword,
                    child: Text(
                      tr('Has oblidat la contrasenya?'),
                      style: TextStyle(color: AppTheme.primaryOf(context)),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryDark,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      elevation: 2,
                    ),
                    onPressed: _isLoading ? null : _handleLogin,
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
                            tr('Iniciar sessió'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: Divider(color: AppTheme.greyDividerOf(context)),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        tr('o bé'),
                        style: TextStyle(
                          color: AppTheme.textSecondaryOf(context),
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Divider(color: AppTheme.greyDividerOf(context)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                GoogleSignInButton(
                  label: tr('Inicia sessió amb Google'),
                  isLoading: _isLoading,
                  onPressed: () =>
                      unawaited(_handleGoogleAuth(GoogleAuth.signIn)),
                ),
                const SizedBox(height: 24),

                Center(
                  child: TextButton(
                    onPressed: () async {
                      final result =
                          await Navigator.pushReplacement<bool, void>(
                            context,
                            MaterialPageRoute<bool>(
                              builder: (context) => const RegisterScreen(),
                            ),
                          );
                      if (result == true && context.mounted) {
                        Navigator.pop(context, true);
                      }
                    },
                    child: RichText(
                      text: TextSpan(
                        text: tr('No tens un compte? '),
                        style: TextStyle(
                          color: AppTheme.textSecondaryOf(context),
                          fontSize: 14,
                        ),
                        children: [
                          TextSpan(
                            text: tr('Registra’t'),
                            style: TextStyle(
                              color: AppTheme.primaryOf(context),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
