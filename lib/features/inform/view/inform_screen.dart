import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Incidents placeholder screen.
class InformScreen extends StatelessWidget {
  const InformScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 64,
              color: AppTheme.primaryDark.withAlpha(100),
            ),
            const SizedBox(height: 16),
            // UI texts kept in Catalan
            Text(
              'Incidents',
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
