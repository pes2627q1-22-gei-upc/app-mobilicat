import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/widgets/auth_form.dart';
import 'package:flutter/material.dart';

/// Canvi de contrasenya des del perfil (US #46).
///
/// El backend la canvia amb un enllaç que envia al correu del compte
/// (`POST /auth/password/forgot`). L'enllaç obre `SetPasswordScreen.reset`,
/// on es tria la nova. També serveix per als comptes de Google.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({required this.email, this.service, super.key});

  /// Correu del compte de l'usuari.
  final String email;

  /// Per defecte, la pantalla en crea un de propi.
  final AuthApiService? service;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final AuthApiService _service = widget.service ?? AuthApiService();

  bool _isLoading = false;
  bool _sent = false;

  @override
  void dispose() {
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  Future<void> _sendLink() async {
    setState(() => _isLoading = true);
    try {
      await _service.requestPasswordReset(email: widget.email);
      if (mounted) setState(() => _sent = true);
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
          tr('Canviar la contrasenya'),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _sent ? _buildSent() : _buildRequest(),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildRequest() => [
    AuthHeading(
      title: tr('Tria una contrasenya nova'),
      message: tr(
        'Per seguretat, t’enviarem un enllaç al correu del teu compte. Obre’l '
        'per triar la contrasenya nova.',
      ),
    ),
    const SizedBox(height: 24),
    Row(
      children: [
        Icon(Icons.email_outlined, color: AppTheme.textSecondaryOf(context)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            widget.email,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 24),
    Text(
      tr('En canviar-la, es tancarà la sessió a tots els teus dispositius.'),
      style: TextStyle(fontSize: 14, color: AppTheme.textSecondaryOf(context)),
    ),
    const SizedBox(height: 32),
    AuthSubmitButton(
      label: tr('Envia l’enllaç'),
      isLoading: _isLoading,
      onPressed: () => unawaited(_sendLink()),
    ),
  ];

  List<Widget> _buildSent() => [
    AuthHeading(
      title: tr('Mira el teu correu'),
      message: tr(
        'Hem enviat un enllaç a {0} per triar la contrasenya nova. Caduca '
        'd’aquí a 1 hora. Si no el veus, mira a la carpeta de correu brossa.',
        [widget.email],
      ),
    ),
    const SizedBox(height: 32),
    AuthSubmitButton(
      label: tr('D’acord'),
      onPressed: () => Navigator.pop(context),
    ),
    const SizedBox(height: 8),
    Center(
      child: TextButton(
        onPressed: _isLoading ? null : () => unawaited(_sendLink()),
        child: Text(tr('Torna a enviar l’enllaç')),
      ),
    ),
  ];
}
