import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Dibuixa els recorreguts actius sobre el mapa.
///
/// Els recorreguts a peu i en bicicleta es mostren amb línia discontínua.
/// La resta de recorreguts es mostren amb línia contínua.
class ItineraryLayer extends StatelessWidget {
  const ItineraryLayer({required this.legs, super.key, this.lineColor});

  final List<RouteLeg> legs;
  final Color? lineColor;

  static const Color outlineWhite = Colors.white;
  static const double routeWidth = 6.0;
  static const double outlineWidth = 9.0;

  @override
  Widget build(BuildContext context) {
    final activeColor = lineColor ?? const Color(0xFF0057FF);
    final polylines = <Polyline>[];

    for (final leg in legs) {
      // No dibuixem recorreguts sense prou punts.
      if (leg.points.length < 2) {
        continue;
      }

      final mode = leg.mode.toUpperCase();
      final isDotted = mode == 'BICYCLE' || mode == 'WALK';

      final pattern = isDotted
          ? const StrokePattern.dotted(spacingFactor: 2)
          : const StrokePattern.solid();

      // Contorn blanc per millorar el contrast sobre el mapa.
      polylines.add(
        Polyline(
          points: leg.points,
          strokeWidth: outlineWidth,
          color: outlineWhite,
          pattern: pattern,
        ),
      );

      // Traçat principal del recorregut.
      polylines.add(
        Polyline(
          points: leg.points,
          strokeWidth: routeWidth,
          color: activeColor,
          pattern: pattern,
        ),
      );
    }

    return PolylineLayer(polylines: polylines);
  }
}
