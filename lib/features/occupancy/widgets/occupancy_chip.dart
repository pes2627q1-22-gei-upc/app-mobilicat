import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:flutter/material.dart';

/// Xip petit amb el nivell d'ocupació: icona i text del color del nivell,
/// p. ex. per a les pròximes sortides.
class OccupancyChip extends StatelessWidget {
  const OccupancyChip({required this.estimate, super.key});

  final OccupancyEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final level = estimate.level;
    final color = AppTheme.readableOf(context, level.color);
    return Tooltip(
      message: estimate.describe(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: level.color.withAlpha(28),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(level.icon, size: 14, color: color),
            const SizedBox(width: 3),
            Text(
              level.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Punt de color amb la icona del nivell, per a la cantonada del marcador
/// d'un vehicle al mapa.
class OccupancyDot extends StatelessWidget {
  const OccupancyDot({required this.level, super.key, this.size = 16});

  final OccupancyLevel level;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: level.label,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: level.color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        child: Icon(level.icon, size: size * 0.62, color: Colors.white),
      ),
    );
  }
}
