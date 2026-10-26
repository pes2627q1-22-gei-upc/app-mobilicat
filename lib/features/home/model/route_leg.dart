import 'package:latlong2/latlong.dart';

class RouteLeg {
  const RouteLeg({required this.mode, required this.points});
  final String mode;
  final List<LatLng> points;
}
