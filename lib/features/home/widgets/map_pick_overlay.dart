import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:flutter/material.dart';

/// Mode "Tria al mapa": una agulla fixa al centre i botons per confirmar.
///
/// L'usuari mou el mapa fins que l'agulla queda sobre el punt que vol.
class MapPickOverlay extends StatelessWidget {
  const MapPickOverlay({
    required this.field,
    required this.onConfirm,
    required this.onCancel,
    super.key,
  });

  final PlannerField field;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final isOrigin = field == PlannerField.origin;
    final topPadding = MediaQuery.of(context).padding.top;

    return Stack(
      children: [
        // L'agulla no ha de bloquejar els gestos del mapa.
        IgnorePointer(
          child: Center(
            child: Padding(
              // La punta de l'agulla (o el centre del cercle d'origen) marca
              // el centre exacte del mapa.
              padding: EdgeInsets.only(bottom: isOrigin ? 0 : 44),
              child: Icon(
                isOrigin ? Icons.trip_origin : Icons.location_on,
                size: 44,
                color: isOrigin
                    ? const Color(0xFF2563EB)
                    : const Color(0xFFE02B28),
              ),
            ),
          ),
        ),
        Positioned(
          top: topPadding + 12,
          left: 16,
          right: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceOf(context),
              borderRadius: BorderRadius.circular(16),
              boxShadow: AppTheme.softShadow,
            ),
            child: Text(
              isOrigin
                  ? tr('Mou el mapa per triar el punt de sortida')
                  : tr('Mou el mapa per triar el destí'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onCancel,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppTheme.surfaceOf(context),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(tr('Cancel·la')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: onConfirm,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    isOrigin ? tr('Fixa l’origen') : tr('Fixa el destí'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
