import 'package:app_mobilicat/features/admin/view/admin_gate.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Adreça del panell d'administració: `mobili.cat/admin` (#287).
const String adminPath = '/admin';

/// El panell només és a la versió web de l'app.
bool get adminPanelAvailable => debugAdminPanelAvailable ?? kIsWeb;

/// Per als tests, que no s'executen a la web.
@visibleForTesting
bool? debugAdminPanelAvailable;

/// La ruta del panell, o null si [settings] és d'una altra pantalla.
Route<void>? adminRouteFor(RouteSettings settings) {
  // També `/admin/` i `/admin?...`
  final path = Uri.tryParse(settings.name ?? '')?.path;
  if (!adminPanelAvailable || (path != adminPath && path != '$adminPath/')) {
    return null;
  }
  return MaterialPageRoute<void>(
    settings: const RouteSettings(name: adminPath),
    builder: (context) => const AdminGate(),
  );
}
