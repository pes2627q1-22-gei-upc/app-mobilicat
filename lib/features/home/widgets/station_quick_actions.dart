import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class StationQuickActions extends StatelessWidget {
  const StationQuickActions({
    required this.onSetOrigin,
    required this.onSetDestination,
    super.key,
  });

  final VoidCallback onSetOrigin;
  final VoidCallback onSetDestination;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Botó Origen (Secundari - Outlined)
        Expanded(
          child: SizedBox(
            height: 46,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primaryDark,
                side: const BorderSide(
                  color: AppTheme.primaryDark,
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              onPressed: onSetOrigin,
              icon: const Icon(Icons.trip_origin, size: 18),
              label: const Text(
                'Origen',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Botó Destí / Com anar-hi (Principal - Elevated)
        Expanded(
          child: SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryDark,
                foregroundColor: Colors.white,
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              onPressed: onSetDestination,
              icon: const Icon(Icons.directions, size: 18),
              label: const Text(
                'Destí',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}