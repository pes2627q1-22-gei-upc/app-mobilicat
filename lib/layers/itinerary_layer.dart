
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/route_leg.dart';

class ItineraryLayer extends StatelessWidget {
  final List<RouteLeg> legs;

  const ItineraryLayer({
    super.key,
    required this.legs,
  });

  static const Color routeBlue = Color(0xFF0057FF);
  static const Color outlineWhite = Colors.white;

  @override
  Widget build(BuildContext context) {
    final polylines = legs
        .where((leg) => leg.points.length >= 2)
        .expand((leg) {
      final mode = leg.mode.toUpperCase();

      // Bicicleta i vianants: línia formada per punts.
      final isDotted = mode == 'BICYCLE' ||
          mode == 'WALK';

      // Gruix visual aproximat segons el tipus de tram.
      // No representa l'amplada real del carrer.
      final double width;

      switch (mode) {
        case 'BUS':
        case 'RAIL':
        case 'TRAM':
        case 'SUBWAY':
          width = 4.0;
          break;

        case 'BICYCLE':
          width = 4.0;
          break;

        case 'WALK':
          width = 3.0;
          break;

        default:
          width = 4.0;
      }

      final pattern = isDotted
          ? StrokePattern.dotted(spacingFactor: 2)
          : StrokePattern.solid();

      return [
        // Primera capa: contorn blanc.
        Polyline(
          points: leg.points,
          strokeWidth: width + 4,
          color: outlineWhite,
          pattern: pattern,
        ),

        // Segona capa: línia blava interior.
        Polyline(
          points: leg.points,
          strokeWidth: width,
          color: routeBlue,
          pattern: pattern,
        ),
      ];
    }).toList();

    return PolylineLayer(
      polylines: polylines,
    );
  }
}
