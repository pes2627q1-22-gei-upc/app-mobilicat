import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:app_mobilicat/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await SessionService.instance.restore();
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
          darkTheme: ThemeData.dark(useMaterial3: true).copyWith(
            colorScheme: ColorScheme.fromSeed(
              seedColor: AppTheme.primaryDark,
              brightness: Brightness.dark,
            ),
            scaffoldBackgroundColor: const Color(0xFF121212),
          ),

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

          home: const AppShell(),
        );
      },
    );
  }
}
