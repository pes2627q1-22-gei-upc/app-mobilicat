import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Recupera la sessió desada: si l'usuari havia iniciat sessió, continua
  // connectat en tornar a obrir l'app.
  await SessionService.instance.restore();
  runApp(const MobiliCatApp());
}

/// Root widget of the MobiliCat application.
class MobiliCatApp extends StatelessWidget {
  const MobiliCatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MobiliCat',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const AppShell(),
    );
  }
}
