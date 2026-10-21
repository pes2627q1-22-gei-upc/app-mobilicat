
import 'package:latlong2/latlong.dart';

class RouteLeg {
  final String mode;
  final List<LatLng> points;

  const RouteLeg({
    required this.mode,
    required this.points,
  });
}
