import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import '../models/route_leg.dart';

class ItineraryLayer extends StatelessWidget {
  final List<RouteLeg> legs;
  final Color? lineColor;

  const ItineraryLayer({
    super.key,
    required this.legs,
    this.lineColor,
  });

  static const Color outlineWhite = Colors.white;

  @override
  Widget build(BuildContext context) {
    final polylines = legs
        .where((leg) => leg.points.length >= 2)
        .expand((leg) {
      final mode = leg.mode.toUpperCase();
      final isDotted = mode == 'BICYCLE' || mode == 'WALK';
      final double width = 6.0;
      final activeColor = lineColor ?? const Color(0xFF0057FF);

      final pattern = isDotted
          ? StrokePattern.dotted(spacingFactor: 2)
          : StrokePattern.solid();

      return [
        // Contorn blanc exterior
        Polyline(
          points: leg.points,
          strokeWidth: width + 3,
          color: outlineWhite,
          pattern: pattern,
        ),
        // Línia principal amb el color oficial
        Polyline(
          points: leg.points,
          strokeWidth: width,
          color: activeColor,
          pattern: pattern,
        ),
      ];
    }).toList();

    return PolylineLayer(
      polylines: polylines,
    );
  }
}