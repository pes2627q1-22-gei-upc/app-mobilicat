import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:latlong2/latlong.dart';

/// Distància màxima a la ruta perquè un avís d'usuari hi compti.
const double userIncidentMaxMeters = 150;

/// Avisos reportats pels usuaris (no oficials) que afecten [itinerary]:
/// - els que indiquen una línia de la ruta (p. ex. "L3"), o
/// - els que són a menys de [maxMeters] del recorregut o d'una parada.
List<IncidentReport> userIncidentsOn(
  Itinerary itinerary,
  Iterable<IncidentReport> incidents, {
  double maxMeters = userIncidentMaxMeters,
}) {
  final lines = {
    for (final leg in itinerary.transitLegs)
      if (leg.line != null) _normalize(leg.line!.shortName),
  };
  final points = [
    ...itinerary.allPoints,
    for (final leg in itinerary.legs) ...[
      leg.from.point,
      leg.to.point,
      for (final stop in leg.intermediateStops) stop.point,
    ],
  ];

  const distance = Distance();
  bool isNear(LatLng location) => points.any(
    (point) => distance.as(LengthUnit.Meter, location, point) <= maxMeters,
  );

  return [
    for (final incident in incidents)
      if (lines.contains(_normalize(incident.lineOrStreet ?? '')) ||
          isNear(incident.location))
        incident,
  ];
}

String _normalize(String text) => text.trim().toUpperCase();
