import 'package:app_mobilicat/features/auth/view/set_password_screen.dart';
import 'package:flutter/material.dart';

/// Camí de l'enllaç del correu per canviar la contrasenya. També és a
/// l'`intent-filter` d'AndroidManifest.xml i al backend.
const String resetPasswordPath = '/reset-password';

/// La pantalla que obre un enllaç a `https://mobili.cat/...`, o null si no en
/// té cap de pròpia.
///
/// [link] és l'enllaç sencer si obre l'app (Android), o només el camí amb els
/// paràmetres si l'app ja era oberta o a la web.
Route<void>? appLinkRoute(String? link) {
  final uri = Uri.tryParse(link ?? '');
  if (uri == null || uri.path != resetPasswordPath) return null;

  return MaterialPageRoute<void>(
    // A la web es queda a l'adreça, i la pàgina es pot recarregar
    settings: RouteSettings(name: link),
    builder: (_) =>
        SetPasswordScreen.reset(token: uri.queryParameters['token'] ?? ''),
  );
}
