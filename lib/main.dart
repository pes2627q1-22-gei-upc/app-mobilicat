import 'dart:async';
import 'dart:math' as math;

import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/core/navigation/app_links.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/core/widgets/animated_logo.dart';
import 'package:app_mobilicat/core/widgets/system_buttons_area.dart';
import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/admin/admin_route.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/notifications/services/push_notifications_service.dart';
import 'package:app_mobilicat/features/routes/services/account_route_preferences_store.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/settings/services/language_sync_service.dart';
import 'package:app_mobilicat/features/settings/services/recommendations_sync_service.dart';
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
  // mobili.cat/admin en lloc de mobili.cat/#/admin, i els mateixos enllaços
  // que obren l'app d'Android. Fora de la web no fa res.
  usePathUrlStrategy();
  WidgetsBinding.instance.addObserver(SharedLinkInbox.instance);
  // La inicialització s'executa mentre es veu l'animació del logotip.
  runApp(_Startup(init: _init()));
}

Future<void> _init() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await SessionService.instance.restore();
  // Programa els avisos de les rutes desades; no cal esperar-ho per obrir.
  unawaited(RouteRemindersService.instance.init());
  // Trajectes programats del calendari.
  unawaited(ScheduledTripsService.instance.init());
  // Notificacions push; només a Android.
  unawaited(PushNotificationsService.createChannels());
  unawaited(PushNotificationsService.instance.init());
  // La ruta que l'usuari estava fent, si n'hi ha.
  unawaited(ActiveRouteStore.instance.init());
  // El backend escriu les notificacions en l'idioma de l'app.
  unawaited(LanguageSyncService.instance.init());
  // Les preferències de ruta del compte.
  unawaited(AccountRoutePreferencesStore.instance.init());
  // Si el compte vol recomanacions de trajectes.
  unawaited(RecommendationsSyncService.instance.init());
}

/// Mostra l'animació del logotip fins que la inicialització i l'animació han
/// acabat, i llavors passa a l'app amb un fons suau. [MobiliCatApp]
/// només es construeix un cop, després de la pantalla d'inici, perquè els
/// enllaços inicials es llegeixen en crear-la.
class _Startup extends StatefulWidget {
  const _Startup({required this.init});

  final Future<void> init;

  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  bool _initDone = false;
  bool _animationDone = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      widget.init
          .catchError((Object error, StackTrace stack) {
            debugPrint('Error en la inicialització: $error');
          })
          .whenComplete(() {
            if (mounted) setState(() => _initDone = true);
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _initDone && _animationDone;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: ready
          ? const MobiliCatApp(key: ValueKey('app'))
          : _Splash(
              key: const ValueKey('splash'),
              onCompleted: () {
                if (mounted) setState(() => _animationDone = true);
              },
            ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.onCompleted, super.key});

  final VoidCallback onCompleted;

  @override
  Widget build(BuildContext context) {
    final shortest = MediaQuery.sizeOf(context).shortestSide;
    // Blau marí de la paleta, tant en mode clar com fosc.
    return ColoredBox(
      color: AppTheme.primaryDark,
      // A Android el primer fotograma pot arribar sense mida de pantalla:
      // l'animació no comença fins que se'n sap la mida.
      child: shortest == 0
          ? const SizedBox.expand()
          : Center(
              child: AnimatedLogo(
                size: math.min(shortest * 0.62, 320),
                onCompleted: onCompleted,
              ),
            ),
    );
  }
}

class MobiliCatApp extends StatelessWidget {
  const MobiliCatApp({super.key});

  static final _navigatorKey = GlobalKey<NavigatorState>();

  /// La pantalla principal, o el panell d'administració. La de canviar la
  /// contrasenya s'hi posa a sobre després del primer fotograma: si el mapa
  /// comença tapat, no té mida i no pot calcular la zona visible.
  static List<Route<void>> _initialRoutes(String link) {
    if (appLinkRoute(link) case final route?) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _navigatorKey.currentState?.push(route),
      );
    }
    return [_homeRoute(RouteSettings(name: link))];
  }

  @override
  Widget build(BuildContext context) {
    final settingsViewModel = SettingsViewModel.instance;

    return ListenableBuilder(
      listenable: settingsViewModel,
      builder: (context, _) {
        return MaterialApp(
          title: 'MobiliCat',
          debugShowCheckedModeBanner: false,
          builder: (context, child) =>
              SystemButtonsArea(child: child ?? const SizedBox.shrink()),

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

          // 3. Pantalla principal i, a sobre, la que obre un enllaç
          navigatorKey: _navigatorKey,
          onGenerateInitialRoutes: _initialRoutes,
          onGenerateRoute: _routeFor,
        );
      },
    );
  }
}

Route<void> _routeFor(RouteSettings settings) =>
    appLinkRoute(settings.name) ?? _homeRoute(settings);

/// El panell d'administració és a /admin, només a la web (US #283). Els enllaços
/// compartits obren el que enllacen (US #290) i qualsevol altra adreça, l'app.
Route<void> _homeRoute(RouteSettings settings) =>
    adminRouteFor(settings) ??
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: Navigator.defaultRouteName),
      builder: (context) => AppShell(initialLink: _sharedLinkIn(settings)),
    );

SharedLink? _sharedLinkIn(RouteSettings settings) {
  final uri = Uri.tryParse(settings.name ?? '');
  return uri == null ? null : SharedLink.tryParse(uri);
}
