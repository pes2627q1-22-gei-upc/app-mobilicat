import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/view/set_password_screen.dart';
import 'package:flutter/material.dart';

/// Inicia la sessió amb un ID token de Google. Si el compte encara no té
/// contrasenya, abans la fa crear. Retorna si l'usuari ha entrat.
Future<bool> signInWithGoogle(
  BuildContext context,
  AuthApiService service,
  String idToken,
) async {
  final pendingTokens = await service.loginWithGoogle(idToken: idToken);
  if (pendingTokens == null) return true;
  if (!context.mounted) return false;

  final created = await Navigator.push<bool>(
    context,
    MaterialPageRoute<bool>(
      builder: (_) => SetPasswordScreen.afterGoogle(
        tokens: pendingTokens,
        service: service,
      ),
    ),
  );
  return created ?? false;
}
