import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/auth/view/register_screen.dart';
import 'package:flutter/material.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<bool> _hasSessionFuture;

  @override
  void initState() {
    super.initState();
    _loadSessionStatus();
  }

  void _loadSessionStatus() {
    _hasSessionFuture = AuthLocalStorage.hasSession();
  }

  Future<void> _handleLogout() async {
    await AuthLocalStorage.clearTokens();

    if (!mounted) return;

    _loadSessionStatus();

    setState(() {});

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Has tancat sessió correctament.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Perfil',
          style: TextStyle(
            color: AppTheme.primaryDark,
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        centerTitle: false,
        actions: [
          // Botó per tancar sessió si l'usuari està identificat.
          FutureBuilder<bool>(
            future: _hasSessionFuture,
            builder: (context, snapshot) {
              final hasSession = snapshot.data ?? false;

              if (!hasSession) {
                return const SizedBox.shrink();
              }

              return IconButton(
                icon: const Icon(Icons.logout, color: AppTheme.primaryDark),
                tooltip: 'Tancar sessió',
                onPressed: _handleLogout,
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<bool>(
        future: _hasSessionFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final hasSession = snapshot.data ?? false;

          if (!hasSession) {
            // Usuari no identificat.
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.account_circle_outlined,
                      size: 64,
                      color: AppTheme.primaryDark.withAlpha(100),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Perfil de MobiliCat',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryDark.withAlpha(150),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Inicia sessió o crea un compte per accedir '
                      'a totes les funcionalitats.',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppTheme.textSecondary.withAlpha(180),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),

                    // Botó d'iniciar sessió.
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryDark,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        onPressed: () async {
                          final result = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute<bool>(
                              builder: (context) => const LoginScreen(),
                            ),
                          );

                          if (!mounted) return;

                          if (result == true) {
                            _loadSessionStatus();
                            setState(() {});
                          }
                        },
                        child: const Text(
                          'Iniciar sessió',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Botó de registrar-se.
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(
                            color: AppTheme.primaryDark,
                            width: 2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        onPressed: () async {
                          final result = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute<bool>(
                              builder: (context) => const RegisterScreen(),
                            ),
                          );

                          if (!mounted) return;

                          if (result == true) {
                            _loadSessionStatus();
                            setState(() {});
                          }
                        },
                        child: const Text(
                          'Crear un compte',
                          style: TextStyle(
                            color: AppTheme.primaryDark,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          // Usuari identificat.
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.account_circle_outlined,
                  size: 64,
                  color: AppTheme.primaryDark.withAlpha(100),
                ),
                const SizedBox(height: 16),
                Text(
                  'Perfil',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryDark.withAlpha(150),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Properament',
                  style: TextStyle(
                    fontSize: 16,
                    color: AppTheme.textSecondary.withAlpha(180),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
