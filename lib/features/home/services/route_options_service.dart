import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:latlong2/latlong.dart';

/// Calcula les maneres d'anar d'un origen a un destí.
abstract interface class RouteOptionsService {
  /// [preferences] són les preferències de ruta de l'usuari (US #24): només
  /// afecten el transport públic.
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
    RoutePreferences preferences,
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
    RoutePreferences preferences = RoutePreferences.defaults,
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

  /// Hi ha rutes, però cap no compleix les preferències de l'usuari.
  static String get noRouteWithPreferencesReason =>
      tr('Cap ruta no compleix les teves preferències.');

  @override
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
    RoutePreferences preferences = RoutePreferences.defaults,
  }) async {
    final results = await Future.wait([
      _transit(origin, destination, preferences),
      _fallback.fetchOptions(origin: origin, destination: destination),
    ]);
    final transit = results[0].single;
    final others = results[1].where((o) => o.mode != TravelMode.transit);

    return [transit, ...others];
  }

  Future<List<RouteOption>> _transit(
    LatLng origin,
    LatLng destination,
    RoutePreferences preferences,
  ) async {
    try {
      final itineraries = await _itinerariesApi.fetchItineraries(
        origin: origin,
        destination: destination,
        preferences: preferences,
      );
      if (itineraries.isEmpty) {
        return [
          RouteOption(
            mode: TravelMode.transit,
            unavailableReason: noRouteReason,
          ),
        ];
      }

      // Sense els mitjans no permesos i en l'ordre de la prioritat triada
      // (per defecte, el que arriba abans). Així funciona encara que el
      // backend no entengui les preferències.
      final sorted = preferences.apply(itineraries);
      if (sorted.isEmpty) {
        return [
          RouteOption(
            mode: TravelMode.transit,
            unavailableReason: noRouteWithPreferencesReason,
          ),
        ];
      }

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
