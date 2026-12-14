import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:app_mobilicat/features/routes/services/route_preferences_store.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Busca com arribar al mateix lloc sense les línies afectades (#308).
///
/// Una ruta activa sempre és de transport públic, sol o combinat: l'alternativa
/// també, i amb les mateixes preferències que el planificador. Anar-hi només
/// amb bici o a peu no és una alternativa.
class AlternativeRouteFinder {
  AlternativeRouteFinder({
    ItinerariesApiService? itineraries,
    this._preferences = const LocalRoutePreferencesStore(),
    Future<LatLng?> Function() currentLocation = _currentLocation,
    this._clock = DateTime.now,
  }) : _itineraries = itineraries ?? ItinerariesApiService(),
       _location = currentLocation;

  final ItinerariesApiService _itineraries;
  final RoutePreferencesStore _preferences;
  final Future<LatLng?> Function() _location;
  final DateTime Function() _clock;

  /// La millor alternativa, o null si no n'hi ha cap o no s'ha pogut buscar.
  Future<Itinerary?> find(ActiveRoute route) async {
    final itinerary = route.itinerary;
    if (itinerary == null || route.affectations.isEmpty) return null;

    final now = _clock();
    final hasStarted = itinerary.startTime.isBefore(now);
    final location = hasStarted ? await _location() : null;
    // Sense ubicació, des d'on comença el tram que està fent.
    final from = hasStarted
        ? itinerary.legs.where((leg) => leg.endTime.isAfter(now)).firstOrNull
        : itinerary.legs.first;
    final origin = location ?? from?.from.point;
    if (origin == null) return null;

    // La bici pròpia no es combina amb el transport públic.
    final preferences = (await _preferences.load()).copyWith(useOwnBike: false);
    final List<Itinerary> options;
    try {
      options = await _itineraries.fetchItineraries(
        origin: origin,
        destination: itinerary.destination.point,
        at: hasStarted ? null : itinerary.startTime,
        preferences: preferences,
      );
    } on ItinerariesException catch (error) {
      debugPrint('No s’ha pogut buscar una alternativa: $error');
      return null;
    }

    final lines = {for (final item in route.affectations) item.lineName};
    final latest = _latestArrival(route, itinerary);
    return preferences
        .apply(options)
        .where(
          (option) =>
              option.hasTransit &&
              !option.legs.any((leg) => lines.contains(leg.line?.shortName)) &&
              (latest == null || option.endTime.isBefore(latest)),
        )
        .firstOrNull
        ?.withEndpointNames(
          origin: location == null ? from!.from.name : tr('La teva ubicació'),
          destination: route.destinationName,
        );
  }

  /// Si només hi ha retards, l'alternativa ha d'arribar abans que la ruta amb
  /// el retard. Amb una incidència no se sap quan arribaria.
  DateTime? _latestArrival(ActiveRoute route, Itinerary itinerary) {
    var delay = 0;
    for (final affectation in route.affectations) {
      if (affectation.type != AffectationType.delay) return null;
      final seconds = affectation.delaySeconds ?? 0;
      if (seconds > delay) delay = seconds;
    }
    return itinerary.endTime.add(Duration(seconds: delay));
  }

  /// La ubicació, si l'usuari ja ha donat permís: aquí no es demana.
  static Future<LatLng?> _currentLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return null;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 10),
        ),
      );
      return LatLng(position.latitude, position.longitude);
    } on Exception catch (error) {
      debugPrint('Sense ubicació per buscar una alternativa: $error');
      return null;
    }
  }
}
