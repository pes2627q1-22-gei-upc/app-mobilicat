import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Bottom card showing current location name ("Barcelona")
/// and draggable handle, serving as visual base for the bottom sheet.
class BottomLocationCard extends StatelessWidget {
  const BottomLocationCard({super.key, this.city = 'Barcelona'});

  /// Name of current city or zone.
  final String city;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 10, bottom: 18, left: 24, right: 24),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF1E1E1E) : AppTheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDarkMode ? 80 : 20),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Centered grey drag handle
          Center(
            child: Container(
              width: 50,
              height: 4.5,
              decoration: BoxDecoration(
                color: isDarkMode ? Colors.white54 : const Color(0xFF8E95A5),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // City title displayed in bold typography as in the mockup
          Text(
            city,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.white : AppTheme.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}
