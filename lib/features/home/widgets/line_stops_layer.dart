import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Un cercle blanc amb la vora del color de la línia a cada parada del
/// recorregut consultat. Les capçaleres (primera i última) són més grans.
class LineStopsLayer extends StatelessWidget {
  const LineStopsLayer({required this.stops, required this.color, super.key});

  /// Parades en ordre de recorregut.
  final List<LatLng> stops;
  final Color color;

  static const double stopRadius = 5;
  static const double terminalRadius = 7;

  @override
  Widget build(BuildContext context) {
    final last = stops.length - 1;

    return CircleLayer(
      circles: [
        for (final (index, point) in stops.indexed)
          CircleMarker(
            point: point,
            radius: index == 0 || index == last ? terminalRadius : stopRadius,
            color: Colors.white,
            borderColor: color,
            borderStrokeWidth: 3,
          ),
      ],
    );
  }
}
