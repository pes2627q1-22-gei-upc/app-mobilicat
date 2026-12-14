import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/bike_availability_checker.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:latlong2/latlong.dart';

/// Calcula les maneres d'anar d'un origen a un destí.
abstract interface class RouteOptionsService {
  /// [preferences] són les preferències de ruta de l'usuari (US #24): només
  /// afecten el transport públic. Amb [targetArrival], cada opció diu si
  /// s'arriba a aquella hora sortint ara (US #29).
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
    RoutePreferences preferences,
    DateTime? targetArrival,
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
    DateTime? targetArrival,
  }) async {
    const distance = Distance();
    final meters =
        distance.as(LengthUnit.Meter, origin, destination) * detourFactor;

    final start = (now ?? DateTime.now)();

    RouteOption estimate(TravelMode mode, double speedKmh) {
      final duration = travelTime(meters, speedKmh);
      final arrival = start.add(duration);
      return RouteOption(
        mode: mode,
        distanceMeters: meters,
        duration: duration,
        isEstimate: true,
        departureTime: start,
        arrivalTime: arrival,
        arrivalEstimate: targetArrival == null
            ? null
            : ArrivalEstimate.direct(arrival: arrival, target: targetArrival),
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

/// Opcions del planificador amb les rutes del backend (#155, US #21).
///
/// `GET /routes` retorna itineraris de diversos mitjans; cadascun va a
/// l'opció del seu mitjà principal (vegeu [Itinerary.mainMode]):
/// - Transport públic: tots els que fan servir alguna línia, també els que
///   hi arriben o en surten amb bici compartida o pròpia (multimodals).
/// - Bici compartida: només si l'usuari l'ha triada al selector.
/// - A peu i en bicicleta: la ruta del backend si n'hi ha; si no, una
///   estimació per distància.
///
/// La durada de cada opció és la del primer itinerari, segons la prioritat
/// de les preferències.
class BackendRouteOptionsService implements RouteOptionsService {
  BackendRouteOptionsService({
    ItinerariesApiService? itinerariesApi,
    RouteOptionsService? fallback,
    BikeAvailabilityChecker? bikeAvailability,
  }) : _itinerariesApi = itinerariesApi ?? ItinerariesApiService(),
       _fallback = fallback ?? const EstimatedRouteOptionsService(),
       _bikeAvailability = bikeAvailability ?? BikeAvailabilityChecker();

  final ItinerariesApiService _itinerariesApi;
  final RouteOptionsService _fallback;

  /// Treu les rutes amb estacions de bici sense bicis o sense lloc.
  final BikeAvailabilityChecker _bikeAvailability;

  static String get noRouteReason => tr('No s’ha trobat cap ruta.');

  /// Hi ha rutes, però cap no compleix les preferències de l'usuari.
  static String get noRouteWithPreferencesReason =>
      tr('Cap ruta no compleix les teves preferències.');

  static String get noBikeShareRouteReason =>
      tr('No s’ha trobat cap ruta amb bici compartida.');

  /// Hi havia rutes amb bici compartida, però les estacions ja no tenen
  /// bicis o lloc lliure.
  static String get noBikeAvailableReason =>
      tr('Ara no hi ha bicis o llocs lliures a les estacions de la ruta.');

  @override
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
    RoutePreferences preferences = RoutePreferences.defaults,
    DateTime? targetArrival,
  }) async {
    final results = await Future.wait([
      _backend(origin, destination, preferences, targetArrival),
      _fallback.fetchOptions(
        origin: origin,
        destination: destination,
        targetArrival: targetArrival,
      ),
    ]);
    final backend = {for (final option in results[0]) option.mode: option};
    final estimates = {for (final option in results[1]) option.mode: option};

    return [
      backend[TravelMode.transit]!,
      if (preferences.useBikeShare) backend[TravelMode.bikeShare]!,
      ?backend[TravelMode.walk] ?? estimates[TravelMode.walk],
      ?backend[TravelMode.bike] ?? estimates[TravelMode.bike],
    ];
  }

  /// Opcions amb les rutes del backend. Sempre hi ha transport públic i bici
  /// compartida (disponibles o amb el motiu); a peu i en bicicleta, només si
  /// el backend n'ha retornat alguna.
  Future<List<RouteOption>> _backend(
    LatLng origin,
    LatLng destination,
    RoutePreferences preferences,
    DateTime? targetArrival,
  ) async {
    final List<Itinerary> fetched;
    try {
      fetched = await _itinerariesApi.fetchItineraries(
        origin: origin,
        destination: destination,
        preferences: preferences,
        targetArrival: targetArrival,
      );
    } on ItinerariesException catch (error) {
      return [
        RouteOption(mode: TravelMode.transit, unavailableReason: error.message),
        RouteOption(
          mode: TravelMode.bikeShare,
          unavailableReason: error.message,
        ),
      ];
    }

    // Sense les rutes amb estacions de bici buides o plenes.
    final checked = await _bikeAvailability.check(fetched);
    final itineraries = checked.itineraries;

    // Sense els mitjans no permesos i en l'ordre de la prioritat triada
    // (per defecte, el que arriba abans). Així funciona encara que el
    // backend no entengui les preferències.
    final sorted = preferences.apply(itineraries);
    final groups = <TravelMode, List<Itinerary>>{};
    for (final itinerary in sorted) {
      groups.putIfAbsent(travelModeOf(itinerary), () => []).add(itinerary);
    }

    final hadTransit = itineraries.any((itinerary) => itinerary.hasTransit);
    final noBikes = checked.discarded > 0;
    return [
      _option(
        TravelMode.transit,
        groups[TravelMode.transit],
        unavailableReason: hadTransit
            ? noRouteWithPreferencesReason
            : noBikes
            ? noBikeAvailableReason
            : noRouteReason,
      ),
      _option(
        TravelMode.bikeShare,
        groups[TravelMode.bikeShare],
        unavailableReason: noBikes
            ? noBikeAvailableReason
            : noBikeShareRouteReason,
      ),
      for (final mode in [TravelMode.walk, TravelMode.bike])
        if (groups[mode] case final group?) _option(mode, group),
    ];
  }

  /// Opció del planificador on va un itinerari del backend.
  static TravelMode travelModeOf(Itinerary itinerary) =>
      switch (itinerary.mainMode) {
        LegMode.bikeShare => TravelMode.bikeShare,
        LegMode.bike => TravelMode.bike,
        LegMode.walk => TravelMode.walk,
        _ => TravelMode.transit,
      };

  static RouteOption _option(
    TravelMode mode,
    List<Itinerary>? itineraries, {
    String? unavailableReason,
  }) {
    if (itineraries == null || itineraries.isEmpty) {
      return RouteOption(mode: mode, unavailableReason: unavailableReason);
    }
    final best = itineraries.first;
    final street = mode != TravelMode.transit;
    return RouteOption(
      mode: mode,
      duration: best.duration,
      itineraries: itineraries,
      // Sense transport públic, la distància i les hores diuen més que el
      // nombre d'itineraris.
      distanceMeters: street
          ? best.walkDistanceMeters + best.bikeDistanceMeters
          : null,
      departureTime: street ? best.startTime : null,
      arrivalTime: street ? best.endTime : null,
      arrivalEstimate: best.arrivalEstimate,
    );
  }
}
