import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Petició de portar el mapa a un lloc concret, p. ex. des de la llista de
/// desats. Cada petició és un objecte nou, de manera que el mateix lloc es pot
/// tornar a obrir.
@immutable
sealed class MapTargetRequest {
  const MapTargetRequest();
}

/// Obre la fitxa d'una parada i hi centra el mapa.
final class OpenStopRequest extends MapTargetRequest {
  const OpenStopRequest(this.stop, {this.showIncidents = false});

  final Stop stop;

  /// Obre la fitxa amb les incidències a la vista.
  final bool showIncidents;
}

/// Obre la fitxa d'una línia, amb el recorregut dibuixat al mapa.
final class OpenLineRequest extends MapTargetRequest {
  const OpenLineRequest(this.line, {this.showIncidents = false});

  final FavouriteLine line;

  /// Obre la fitxa per la pestanya d'incidències.
  final bool showIncidents;
}

/// Obre el planificador amb l'origen i el destí ja triats.
final class OpenRouteRequest extends MapTargetRequest {
  const OpenRouteRequest({
    required this.origin,
    required this.destination,
    this.itinerary,
  });

  final PlannerPlace origin;
  final PlannerPlace destination;

  /// Itinerari compartit: se n'obre el detall i, en tornar enrere, hi ha el
  /// planificador amb les opcions d'ara.
  final Itinerary? itinerary;
}

/// Centra el mapa en un punt. Amb [agencyId] i [stationId] (una estació de
/// bicicletes desada), també n'obre la fitxa.
final class ShowPointRequest extends MapTargetRequest {
  const ShowPointRequest(
    this.point, {
    this.agencyId,
    this.stationId,
    this.stationName,
  });

  final LatLng point;

  /// Estació de bicicletes de la qual s'obre la fitxa; sense, només es centra.
  final String? agencyId;
  final String? stationId;

  /// Nom de l'estació, mentre la fitxa encara no n'ha carregat les dades.
  final String? stationName;

  bool get opensBikeStation =>
      (agencyId?.isNotEmpty ?? false) && (stationId?.isNotEmpty ?? false);
}

/// Bústia on qualsevol pantalla (el perfil des de la pestanya o des del botó
/// del mapa) deixa una petició per al mapa. `AppShell` l'atén: tanca les
/// pantalles obertes, mostra la pestanya del mapa i li passa la petició.
class MapTargetInbox {
  /// Instància de l'app. Es pot substituir als tests.
  static MapTargetInbox instance = MapTargetInbox();

  final ValueNotifier<MapTargetRequest?> requests = ValueNotifier(null);

  // ignore: use_setters_to_change_properties, és una ordre, no una propietat.
  void post(MapTargetRequest request) => requests.value = request;
}
