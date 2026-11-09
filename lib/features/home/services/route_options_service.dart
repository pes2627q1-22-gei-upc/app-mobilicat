import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:latlong2/latlong.dart';

/// Calcula les maneres d'anar d'un origen a un destí.
///
/// Quan el backend tingui l'endpoint de planificació d'itineraris (Taiga
/// #154/#155), n'hi haurà una implementació que el consulti.
abstract interface class RouteOptionsService {
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
  });
}

/// Estimació local, sense servidor, a partir de la distància en línia recta.
///
/// El transport públic es retorna com a no disponible fins que existeixi
/// l'endpoint de rutes.
class EstimatedRouteOptionsService implements RouteOptionsService {
  const EstimatedRouteOptionsService();

  /// Els carrers no són rectes: allarguem la distància en línia recta.
  static const double detourFactor = 1.3;
  static const double walkingSpeedKmh = 4.8;
  static const double cyclingSpeedKmh = 15;

  static const String transitUnavailableReason =
      'Les rutes en transport públic encara no estan disponibles.';

  @override
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
  }) async {
    const distance = Distance();
    final meters =
        distance.as(LengthUnit.Meter, origin, destination) * detourFactor;

    return [
      const RouteOption(
        mode: TravelMode.transit,
        unavailableReason: transitUnavailableReason,
      ),
      RouteOption(
        mode: TravelMode.walk,
        distanceMeters: meters,
        duration: travelTime(meters, walkingSpeedKmh),
        isEstimate: true,
      ),
      RouteOption(
        mode: TravelMode.bike,
        distanceMeters: meters,
        duration: travelTime(meters, cyclingSpeedKmh),
        isEstimate: true,
      ),
    ];
  }

  static Duration travelTime(double meters, double speedKmh) {
    final metersPerSecond = speedKmh * 1000 / 3600;
    return Duration(seconds: (meters / metersPerSecond).round());
  }
}
