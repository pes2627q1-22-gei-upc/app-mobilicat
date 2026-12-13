import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/share/model/itinerary_codec.dart';
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';

/// Enllaç a una pantalla de l'app que es pot compartir (US #290):
///
/// - `mobili.cat/parada/{agencyId}/{stopId}`
/// - `mobili.cat/ruta?de=41.38,2.17&a=41.40,2.19&nomDe=…&nomA=…&i=…`
/// - `mobili.cat/incidencia/{incidentId}`
@immutable
sealed class SharedLink {
  const SharedLink();

  static const String stopPath = 'parada';
  static const String routePath = 'ruta';
  static const String incidentPath = 'incidencia';

  static const int _maxLabelLength = 120;

  List<String> get _segments;
  Map<String, String>? get _query => null;

  /// Llegeix una adreça de l'app. Null si no és un enllaç compartit o si li
  /// falta alguna cosa.
  static SharedLink? tryParse(Uri uri) {
    final List<String> segments;
    final Map<String, String> query;
    try {
      segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
      query = uri.queryParameters;
    } on FormatException {
      return null; // Un % mal escrit
    }
    switch (segments) {
      case [stopPath, final agencyId, final stopId]:
        return SharedStopLink(agencyId: agencyId, stopId: stopId);
      case [incidentPath, final incidentId]:
        return SharedIncidentLink(incidentId);
      case [routePath]:
        final origin = _place(query['de'], query['nomDe']);
        final destination = _place(query['a'], query['nomA']);
        if (origin == null || destination == null) return null;
        return SharedRouteLink(
          origin: origin,
          destination: destination,
          itinerary: ItineraryCodec.tryDecode(query['i']),
        );
      default:
        return null;
    }
  }

  static PlannerPlace? _place(String? coordinates, String? label) {
    final parts = coordinates?.split(',');
    if (parts == null || parts.length != 2) return null;
    final latitude = double.tryParse(parts[0]);
    final longitude = double.tryParse(parts[1]);
    // Així també es descarta NaN
    if (latitude == null ||
        longitude == null ||
        !(latitude.abs() <= 90 && longitude.abs() <= 180)) {
      return null;
    }
    final point = LatLng(latitude, longitude);
    final name = label?.trim() ?? '';
    if (name.isEmpty) return PlannerPlace.mapPoint(point);
    return PlannerPlace.address(
      label: name.characters.take(_maxLabelLength).toString(),
      point: point,
    );
  }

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

/// Una ruta: l'origen, el destí i l'itinerari triat, que va sencer dins de
/// l'enllaç perquè el backend no els guarda.
final class SharedRouteLink extends SharedLink {
  const SharedRouteLink({
    required this.origin,
    required this.destination,
    this.itinerary,
  });

  final PlannerPlace origin;
  final PlannerPlace destination;

  /// Null si no hi cabia o no s'ha pogut llegir: s'obre el planificador.
  final Itinerary? itinerary;

  @override
  List<String> get _segments => [SharedLink.routePath];

  @override
  Map<String, String> get _query => {
    'de': _coordinates(origin.point),
    'a': _coordinates(destination.point),
    'nomDe': origin.label,
    'nomA': destination.label,
    if (itinerary case final itinerary?) 'i': ?ItineraryCodec.encode(itinerary),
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
