import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:latlong2/latlong.dart';

/// Distància màxima a la ruta perquè un avís d'usuari hi compti.
const double userIncidentMaxMeters = 150;

/// Avisos reportats pels usuaris (no oficials) que afecten [itinerary]: els
/// d'una parada a menys de [maxMeters] del recorregut o d'una parada seva.
///
/// Les incidències només de línia no porten ubicació i el backend les
/// identifica amb el seu routeId, que no és el de la línia d'OTP: encara no
/// es poden relacionar amb una ruta.
List<IncidentReport> userIncidentsOn(
  Itinerary itinerary,
  Iterable<IncidentReport> incidents, {
  double maxMeters = userIncidentMaxMeters,
}) {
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
      if (incident.source == IncidentSource.community &&
          incident.location != null &&
          isNear(incident.location!))
        incident,
  ];
}
