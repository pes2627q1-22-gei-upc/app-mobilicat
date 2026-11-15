import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Profile placeholder screen.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_circle_outlined,
              size: 64,
              color: AppTheme.primaryDark.withAlpha(100),
            ),
            const SizedBox(height: 16),
            // UI texts kept in Catalan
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
      ),
    );
  }
}
