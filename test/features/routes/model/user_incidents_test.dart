import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/user_incidents.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../fixtures/sample_itinerary.dart';

IncidentReport _incident(LatLng location, {String? lineOrStreet}) =>
    IncidentReport(
      type: IncidentType.crowding,
      severity: IncidentSeverity.medium,
      location: location,
      lineOrStreet: lineOrStreet,
    );

void main() {
  final itinerary = sampleItinerary(DateTime(2026, 11, 22));

  test('compta els avisos a prop del recorregut o d’una parada', () {
    // Al costat de Passeig de Gràcia, parada intermèdia de la L3.
    final near = _incident(const LatLng(41.3917, 2.1651));
    // Badalona: lluny de la ruta.
    final far = _incident(const LatLng(41.4500, 2.2470));

    expect(userIncidentsOn(itinerary, [near, far]), [near]);
  });

  test('compta els avisos d’una línia de la ruta encara que siguin lluny', () {
    final onLine = _incident(const LatLng(41.45, 2.247), lineOrStreet: ' l5 ');
    final otherLine = _incident(const LatLng(41.45, 2.247), lineOrStreet: 'L1');

    expect(userIncidentsOn(itinerary, [onLine, otherLine]), [onLine]);
  });

  test('sense avisos, cap', () {
    expect(userIncidentsOn(itinerary, const []), isEmpty);
  });

  test('una incidència oficial a diversos trams compta un sol cop', () {
    final base = itinerary.legs;
    ItineraryLeg withAlerts(ItineraryLeg leg, List<ItineraryAlert> alerts) =>
        ItineraryLeg(
          mode: leg.mode,
          from: leg.from,
          to: leg.to,
          startTime: leg.startTime,
          endTime: leg.endTime,
          line: leg.line,
          alerts: alerts,
        );

    const strike = ItineraryAlert(id: 'tmb:VAGA', title: 'Vaga L3 i L5');
    const lift = ItineraryAlert(id: 'tmb:ASC', title: 'Ascensor');
    final legs = [
      for (final leg in base)
        if (leg.mode.isTransit)
          withAlerts(leg, [strike, if (leg.line!.shortName == 'L5') lift])
        else
          leg,
    ];

    expect(Itinerary(legs: legs).alerts, [strike, lift]);
  });
}
