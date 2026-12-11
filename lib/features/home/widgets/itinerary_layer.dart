import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Dibuixa els recorreguts actius sobre el mapa.
///
/// - A peu ([walkMode]): línia de punts, p. ex. els enllaços entre una
///   parada i una estació de bicis (US #21, #117).
/// - En bicicleta ([bikeMode], o `BICYCLE`): línia de traços (#116).
/// - La resta (transport públic): línia contínua.
class ItineraryLayer extends StatelessWidget {
  const ItineraryLayer({required this.legs, super.key, this.lineColor});

  final List<RouteLeg> legs;
  final Color? lineColor;

  static const String walkMode = 'WALK';
  static const String bikeMode = 'BIKE';

  static const Color outlineWhite = Colors.white;
  static const double routeWidth = 6;
  static const double outlineWidth = 9;

  @override
  Widget build(BuildContext context) {
    final activeColor = lineColor ?? const Color(0xFF0057FF);
    final polylines = <Polyline>[];

    for (final leg in legs) {
      // No dibuixem recorreguts sense prou punts.
      if (leg.points.length < 2) {
        continue;
      }

      final pattern = switch (leg.mode.toUpperCase()) {
        walkMode => const StrokePattern.dotted(spacingFactor: 2),
        bikeMode || 'BICYCLE' => StrokePattern.dashed(segments: const [14, 7]),
        _ => const StrokePattern.solid(),
      };

      polylines
        // Contorn blanc per millorar el contrast sobre el mapa.
        ..add(
          Polyline(
            points: leg.points,
            strokeWidth: outlineWidth,
            color: outlineWhite,
            pattern: pattern,
          ),
        )
        // Traçat principal del recorregut.
        ..add(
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
