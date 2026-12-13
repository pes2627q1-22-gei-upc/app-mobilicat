import 'dart:async';

import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/admin/admin_route.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/notifications/services/push_notifications_service.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:app_mobilicat/features/share/model/shared_link.dart';
import 'package:app_mobilicat/features/share/services/shared_link_opener.dart';
import 'package:app_mobilicat/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // mobili.cat/admin en lloc de mobili.cat/#/admin. Fora de la web no fa res.
  usePathUrlStrategy();
  WidgetsBinding.instance.addObserver(SharedLinkInbox.instance);
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await SessionService.instance.restore();
  // Programa els avisos de les rutes desades; no cal esperar-ho per obrir.
  unawaited(RouteRemindersService.instance.init());
  // Notificacions push de les denúncies; només a Android.
  unawaited(PushNotificationsService.createChannel());
  unawaited(PushNotificationsService.instance.init());
  runApp(const MobiliCatApp());
}

class MobiliCatApp extends StatelessWidget {
  const MobiliCatApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settingsViewModel = SettingsViewModel.instance;

    return ListenableBuilder(
      listenable: settingsViewModel,
      builder: (context, _) {
        return MaterialApp(
          title: 'MobiliCat',
          debugShowCheckedModeBanner: false,

          // 1. Tema Clar i Fosc global
          themeMode: settingsViewModel.themeMode,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,

          // 2. Idioma i Localitzacions globals per a tota l'app
          locale: settingsViewModel.locale,
          supportedLocales: const [
            Locale('ca', ''),
            Locale('es', ''),
            Locale('en', ''),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],

          // El panell d'administració és a /admin, només a la web (US #283).
          // Els enllaços compartits obren el que enllacen (US #290) i
          // qualsevol altra adreça, l'app.
          onGenerateInitialRoutes: (path) => [
            _routeFor(RouteSettings(name: path)),
          ],
          onGenerateRoute: _routeFor,
        );
      },
    );
  }
}

Route<void> _routeFor(RouteSettings settings) =>
    adminRouteFor(settings) ??
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/'),
      builder: (context) => AppShell(initialLink: _sharedLinkIn(settings)),
    );

SharedLink? _sharedLinkIn(RouteSettings settings) {
  final uri = Uri.tryParse(settings.name ?? '');
  return uri == null ? null : SharedLink.tryParse(uri);
}
