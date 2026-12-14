import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Marques d'origen i destí del planificador, unides per una línia de punts.
///
/// La línia és recta: només indica la direcció, no el recorregut real.
class PlannerMarkersLayer extends StatelessWidget {
  const PlannerMarkersLayer({
    required this.origin,
    required this.destination,
    super.key,
  });

  final PlannerPlace? origin;
  final PlannerPlace? destination;

  static const Color originColor = Color(0xFF2563EB);
  static const Color destinationColor = Color(0xFFE02B28);

  @override
  Widget build(BuildContext context) {
    final origin = this.origin;
    final destination = this.destination;

    return Stack(
      children: [
        if (origin != null && destination != null)
          PolylineLayer(
            polylines: [
              Polyline(
                points: <LatLng>[origin.point, destination.point],
                color: AppTheme.navyOf(context, AppTheme.primaryMedium),
                strokeWidth: 4,
                pattern: const StrokePattern.dotted(),
              ),
            ],
          ),
        MarkerLayer(
          rotate: true,
          markers: [
            // La ubicació actual ja té la seva pròpia marca blava.
            if (origin != null && origin.kind != PlaceKind.currentLocation)
              Marker(
                point: origin.point,
                width: 22,
                height: 22,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: originColor, width: 5),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            if (destination != null)
              Marker(
                point: destination.point,
                width: 44,
                height: 44,
                // La punta de l'agulla queda sobre el punt.
                alignment: Alignment.topCenter,
                child: const Icon(
                  Icons.location_on,
                  size: 44,
                  color: destinationColor,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
