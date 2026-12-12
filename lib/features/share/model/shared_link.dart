import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Enllaç a una pantalla de l'app que es pot compartir (US #290):
///
/// - `mobili.cat/parada/{agencyId}/{stopId}`
/// - `mobili.cat/ruta?de=41.38,2.17&a=41.40,2.19&nomDe=…&nomA=…`
/// - `mobili.cat/incidencia/{incidentId}`
@immutable
sealed class SharedLink {
  const SharedLink();

  static const String stopPath = 'parada';
  static const String routePath = 'ruta';
  static const String incidentPath = 'incidencia';

  List<String> get _segments;
  Map<String, String>? get _query => null;

  /// L'adreça completa a partir de la de la web ([base]).
  Uri toUri(String base) =>
      Uri.parse(base).replace(pathSegments: _segments, queryParameters: _query);
}

final class SharedStopLink extends SharedLink {
  const SharedStopLink({required this.agencyId, required this.stopId});

  final String agencyId;
  final String stopId;

  @override
  List<String> get _segments => [SharedLink.stopPath, agencyId, stopId];
}

/// Una ruta es comparteix per l'origen i el destí: els itineraris no es
/// guarden enlloc i el que arriba més tard ha de veure els d'aquell moment.
final class SharedRouteLink extends SharedLink {
  const SharedRouteLink({required this.origin, required this.destination});

  final PlannerPlace origin;
  final PlannerPlace destination;

  @override
  List<String> get _segments => [SharedLink.routePath];

  @override
  Map<String, String> get _query => {
    'de': _coordinates(origin.point),
    'a': _coordinates(destination.point),
    'nomDe': origin.label,
    'nomA': destination.label,
  };

  /// Amb 5 decimals (un metre) n'hi ha prou.
  static String _coordinates(LatLng point) =>
      '${point.latitude.toStringAsFixed(5)},'
      '${point.longitude.toStringAsFixed(5)}';
}

final class SharedIncidentLink extends SharedLink {
  const SharedIncidentLink(this.incidentId);

  final String incidentId;

  @override
  List<String> get _segments => [SharedLink.incidentPath, incidentId];
}
