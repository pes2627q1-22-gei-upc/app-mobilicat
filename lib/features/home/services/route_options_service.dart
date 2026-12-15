import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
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

/// Opcions del planificador amb les rutes del backend (#155, US #21).
///
/// `GET /routes` retorna itineraris de diversos mitjans; cadascun va a
/// l'opció del seu mitjà principal (vegeu [Itinerary.mainMode]):
/// - Transport públic: tots els que fan servir alguna línia, també els que
///   hi arriben o en surten amb bici compartida o pròpia (multimodals).
/// - Bici compartida: només si l'usuari l'ha triada al selector.
/// - A peu i en bicicleta: es demanen directament al backend (`modes=WALK` i
///   `modes=BIKE`), en paral·lel, amb el recorregut real pels carrers. Mai
///   s'estima per distància.
///
/// La durada de cada opció és la del primer itinerari, segons la prioritat
/// de les preferències.
class BackendRouteOptionsService implements RouteOptionsService {
  BackendRouteOptionsService({
    ItinerariesApiService? itinerariesApi,
    BikeAvailabilityChecker? bikeAvailability,
  }) : _itinerariesApi = itinerariesApi ?? ItinerariesApiService(),
       _bikeAvailability = bikeAvailability ?? BikeAvailabilityChecker();

  final ItinerariesApiService _itinerariesApi;

  /// Treu les rutes amb estacions de bici sense bicis o sense lloc.
  final BikeAvailabilityChecker _bikeAvailability;

  /// Les rutes a peu i en bici van a part i sovint triguen menys: si no
  /// responen aviat, l'opció queda no disponible sense frenar la resta.
  static const Duration directTimeout = Duration(seconds: 15);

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
    // A peu i en bicicleta es demanen a part (`modes=WALK` / `modes=BIKE`),
    // en paral·lel amb la ruta principal: tornen el recorregut real.
    final results = await Future.wait([
      _backend(origin, destination, preferences, targetArrival),
      _direct(
        TravelMode.walk,
        'WALK',
        origin,
        destination,
        preferences,
        targetArrival,
      ),
      _direct(
        TravelMode.bike,
        'BIKE',
        origin,
        destination,
        preferences,
        targetArrival,
      ),
    ]);
    final backend = {for (final option in results[0]) option.mode: option};

    return [
      backend[TravelMode.transit]!,
      if (preferences.useBikeShare) backend[TravelMode.bikeShare]!,
      results[1].first,
      results[2].first,
    ];
  }

  /// Ruta a peu o en bici ([apiMode]) d'un extrem a l'altre. Mai llença:
  /// un error o una resposta buida deixen només aquesta opció no disponible.
  Future<List<RouteOption>> _direct(
    TravelMode mode,
    String apiMode,
    LatLng origin,
    LatLng destination,
    RoutePreferences preferences,
    DateTime? targetArrival,
  ) async {
    try {
      final itineraries = await _itinerariesApi.fetchItineraries(
        origin: origin,
        destination: destination,
        preferences: preferences,
        targetArrival: targetArrival,
        modes: apiMode,
        timeout: directTimeout,
      );
      // Només rutes del mitjà demanat (res de transport públic pel mig).
      final own = [
        for (final itinerary in itineraries)
          if (travelModeOf(itinerary) == mode) itinerary,
      ];
      return [_option(mode, own, unavailableReason: noRouteReason)];
    } on ItinerariesException catch (error) {
      return [RouteOption(mode: mode, unavailableReason: error.message)];
    } on Object {
      return [
        RouteOption(
          mode: mode,
          unavailableReason: const ItinerariesException(
            ItinerariesErrorKind.connection,
          ).message,
        ),
      ];
    }
  }

  /// Opcions amb la ruta principal del backend: sempre hi ha transport públic
  /// i bici compartida (disponibles o amb el motiu).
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
