import 'dart:async';

import 'package:google_identity_services_web/oauth2.dart';

/// Obre la finestra de Google perquè l'usuari doni permís per a [scopes], i
/// retorna el codi d'autorització, o null si cancel·la.
///
/// No es fa amb `google_sign_in_web`: només demana els permisos amb què
/// s'ha iniciat el plugin. La llibreria de Google ja la carrega ell en obrir
/// l'app.
Future<String?> requestWebAuthCode({
  required String clientId,
  required List<String> scopes,
}) {
  final code = Completer<String?>();
  oauth2
      .initCodeClient(
        CodeClientConfig(
          client_id: clientId,
          scope: scopes,
          ux_mode: UxMode.popup,
          select_account: true,
          callback: (response) {
            if (code.isCompleted) return;
            final error = response.error;
            if (error == null || error == 'access_denied') {
              code.complete(response.code);
            } else {
              code.completeError(Exception('Google: $error'));
            }
          },
          error_callback: (error) {
            if (code.isCompleted) return;
            if (error?.type == GoogleIdentityServicesErrorType.popup_closed) {
              code.complete(null);
            } else {
              code.completeError(Exception('Google: ${error?.type}'));
            }
          },
        ),
      )
      .requestCode();
  return code.future;
}
