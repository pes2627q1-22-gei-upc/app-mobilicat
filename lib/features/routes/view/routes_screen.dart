import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Routes placeholder screen.
class RoutesScreen extends StatelessWidget {
  const RoutesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.route,
              size: 64,
              color: AppTheme.primaryDark.withAlpha(100),
            ),
            const SizedBox(height: 16),
            // UI texts kept in Catalan
            Text(
              'Rutes',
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
