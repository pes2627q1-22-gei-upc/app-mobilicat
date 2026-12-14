import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class StationQuickActions extends StatelessWidget {
  const StationQuickActions({
    required this.onSetOrigin,
    required this.onSetDestination,
    super.key,
    this.onShare,
  });

  final VoidCallback onSetOrigin;
  final VoidCallback onSetDestination;

  /// Compartir la parada (#291); sense, no hi ha el botó.
  final void Function(BuildContext buttonContext)? onShare;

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
                foregroundColor: AppTheme.primaryOf(context),
                side: BorderSide(
                  color: AppTheme.primaryOf(context),
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              onPressed: onSetOrigin,
              icon: const Icon(Icons.trip_origin, size: 18),
              label: Text(
                tr('Origen'),
                style: const TextStyle(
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
              label: Text(
                tr('Destí'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
        if (onShare case final onShare?) ...[
          const SizedBox(width: 12),
          SizedBox(
            width: 46,
            height: 46,
            child: Builder(
              builder: (context) => IconButton.outlined(
                tooltip: tr('Comparteix la parada'),
                style: IconButton.styleFrom(
                  foregroundColor: AppTheme.primaryOf(context),
                  side: BorderSide(
                    color: AppTheme.primaryOf(context),
                    width: 1.5,
                  ),
                ),
                onPressed: () => onShare(context),
                icon: const Icon(Icons.share_rounded, size: 18),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
