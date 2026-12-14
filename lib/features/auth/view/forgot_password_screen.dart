import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/validators/account_validators.dart';
import 'package:app_mobilicat/features/auth/widgets/auth_form.dart';
import 'package:flutter/material.dart';

/// Demana el correu de l'usuari i li envia un enllaç per canviar la
/// contrasenya. L'enllaç obre `SetPasswordScreen.reset`.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({this.initialEmail = '', this.service, super.key});

  final String initialEmail;

  /// Per defecte, la pantalla en crea un de propi.
  final AuthApiService? service;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _emailController = TextEditingController(
    text: widget.initialEmail,
  );

  late final AuthApiService _service = widget.service ?? AuthApiService();

  bool _isLoading = false;

  /// El correu que ha demanat l'enllaç, o null si encara no s'ha demanat.
  String? _sentTo;

  @override
  void dispose() {
    _emailController.dispose();
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final email = _emailController.text.trim();
    try {
      await _service.requestPasswordReset(email: email);
      if (mounted) setState(() => _sentTo = email);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        backgroundColor: AppTheme.screenOf(context),
        elevation: 0,
        iconTheme: IconThemeData(color: AppTheme.primaryOf(context)),
        title: Text(
          tr('Recuperar la contrasenya'),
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
          child: switch (_sentTo) {
            final email? => _buildSent(email),
            null => _buildForm(),
          },
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthHeading(
            title: tr('Has oblidat la contrasenya?'),
            message: tr(
              'Escriu el correu del teu compte i t’hi enviarem un enllaç per '
              'triar-ne una de nova.',
            ),
          ),
          const SizedBox(height: 32),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: _isLoading ? null : (_) => unawaited(_submit()),
            decoration: InputDecoration(
              labelText: tr('Correu electrònic'),
              prefixIcon: const Icon(Icons.email_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            validator: validateEmail,
          ),
          const SizedBox(height: 32),
          AuthSubmitButton(
            label: tr('Envia l’enllaç'),
            isLoading: _isLoading,
            onPressed: () => unawaited(_submit()),
          ),
        ],
      ),
    );
  }

  /// No diu si el correu té compte: el backend tampoc no ho diu.
  Widget _buildSent(String email) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuthHeading(
          title: tr('Mira el teu correu'),
          message: tr(
            'Si {0} té un compte, hi trobaràs un enllaç per triar una '
            'contrasenya nova. Caduca d’aquí a 1 hora. Si no el veus, mira '
            'a la carpeta de correu brossa.',
            [email],
          ),
        ),
        const SizedBox(height: 32),
        AuthSubmitButton(
          label: tr('D’acord'),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
