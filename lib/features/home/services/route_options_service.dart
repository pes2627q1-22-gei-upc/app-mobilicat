import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:latlong2/latlong.dart';

/// Calcula les maneres d'anar d'un origen a un destí.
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
  const EstimatedRouteOptionsService({this.now});

  /// Rellotge injectable (per defecte, [DateTime.now]); permet fixar l'hora
  /// als tests.
  final DateTime Function()? now;

  /// Els carrers no són rectes: allarguem la distància en línia recta.
  static const double detourFactor = 1.3;
  static const double walkingSpeedKmh = 4.8;
  static const double cyclingSpeedKmh = 15;

  static String get transitUnavailableReason =>
      tr('Les rutes en transport públic encara no estan disponibles.');

  @override
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
  }) async {
    const distance = Distance();
    final meters =
        distance.as(LengthUnit.Meter, origin, destination) * detourFactor;

    final start = (now ?? DateTime.now)();

    RouteOption estimate(TravelMode mode, double speedKmh) {
      final duration = travelTime(meters, speedKmh);
      return RouteOption(
        mode: mode,
        distanceMeters: meters,
        duration: duration,
        isEstimate: true,
        departureTime: start,
        arrivalTime: start.add(duration),
      );
    }

    return [
      RouteOption(
        mode: TravelMode.transit,
        unavailableReason: transitUnavailableReason,
      ),
      estimate(TravelMode.walk, walkingSpeedKmh),
      estimate(TravelMode.bike, cyclingSpeedKmh),
    ];
  }

  static Duration travelTime(double meters, double speedKmh) {
    final metersPerSecond = speedKmh * 1000 / 3600;
    return Duration(seconds: (meters / metersPerSecond).round());
  }
}

/// Opcions del planificador amb el transport públic del backend (#155).
///
/// - Transport públic: itineraris reals de `GET /routes` (#154). La durada
///   és la de l'itinerari que arriba abans.
/// - A peu i en bicicleta: el backend no les calcula, de manera que es
///   mantenen les estimacions per distància.
class BackendRouteOptionsService implements RouteOptionsService {
  BackendRouteOptionsService({
    ItinerariesApiService? itinerariesApi,
    RouteOptionsService? fallback,
  }) : _itinerariesApi = itinerariesApi ?? ItinerariesApiService(),
       _fallback = fallback ?? const EstimatedRouteOptionsService();

  final ItinerariesApiService _itinerariesApi;
  final RouteOptionsService _fallback;

  static String get noRouteReason => tr('No s’ha trobat cap ruta.');

  @override
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final results = await Future.wait([
      _transit(origin, destination),
      _fallback.fetchOptions(origin: origin, destination: destination),
    ]);
    final transit = results[0].single;
    final others = results[1].where((o) => o.mode != TravelMode.transit);

    return [transit, ...others];
  }

  Future<List<RouteOption>> _transit(LatLng origin, LatLng destination) async {
    try {
      final itineraries = await _itinerariesApi.fetchItineraries(
        origin: origin,
        destination: destination,
      );
      if (itineraries.isEmpty) {
        return [
          RouteOption(
            mode: TravelMode.transit,
            unavailableReason: noRouteReason,
          ),
        ];
      }

      // El que arriba abans primer; a igualtat, el que dura menys.
      final sorted = [...itineraries]
        ..sort((a, b) {
          final byArrival = a.endTime.compareTo(b.endTime);
          return byArrival != 0 ? byArrival : a.duration.compareTo(b.duration);
        });

      return [
        RouteOption(
          mode: TravelMode.transit,
          duration: sorted.first.duration,
          itineraries: sorted,
        ),
      ];
    } on ItinerariesException catch (error) {
      return [
        RouteOption(mode: TravelMode.transit, unavailableReason: error.message),
      ];
    }
  }
}
