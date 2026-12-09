import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('IncidentReport.fromJson (IncidentResponseDto)', () {
    test('una incidència d’usuari a una parada', () {
      final incident = IncidentReport.fromJson(const {
        'incidentId': 'a1b2',
        'type': 'SERVICE_CUT',
        'source': 'COMMUNITY',
        'status': 'ACTIVE',
        'agencyId': 'ag-1',
        'routeId': null,
        'stopId': 'st-1',
        'location': {
          'type': 'Point',
          'coordinates': [2.1734, 41.3851],
        },
        'description': 'Ascensor espatllat',
        'startsAt': '2026-12-09T10:00:00Z',
        'endsAt': '2026-12-09T12:00:00Z',
        'createdAt': '2026-12-09T10:00:00Z',
        'isMine': false,
      });

      expect(incident.id, 'a1b2');
      expect(incident.type, IncidentType.serviceCut);
      expect(incident.source, IncidentSource.community);
      expect(incident.status, IncidentStatus.active);
      expect(incident.stopId, 'st-1');
      expect(incident.routeId, isNull);
      expect(incident.targetKind, IncidentTargetKind.stop);
      expect(incident.location, const LatLng(41.3851, 2.1734));
      expect(incident.description, 'Ascensor espatllat');
      expect(incident.endsAt, DateTime.utc(2026, 12, 9, 12).toLocal());
      expect(incident.canBeRated, isTrue);
    });

    test('una oficial de línia, sense ubicació ni final', () {
      final incident = IncidentReport.fromJson(const {
        'incidentId': 'off-1',
        'type': 'DETOUR',
        'source': 'OFFICIAL',
        'routeId': 'rt-1',
        'location': null,
        'endsAt': null,
      });

      expect(incident.source, IncidentSource.official);
      expect(incident.targetKind, IncidentTargetKind.line);
      expect(incident.location, isNull);
      expect(incident.endsAt, isNull);
      // Les oficials no es valoren.
      expect(incident.canBeRated, isFalse);
    });

    test('la pròpia no es pot valorar', () {
      final incident = IncidentReport.fromJson(const {
        'incidentId': 'm1',
        'type': 'DELAY',
        'source': 'COMMUNITY',
        'isMine': true,
      });

      expect(incident.isMine, isTrue);
      expect(incident.canBeRated, isFalse);
    });

    test('tipus desconegut: Altres', () {
      expect(
        IncidentReport.fromJson(const {'type': 'STRIKE'}).type,
        IncidentType.other,
      );
    });
  });

  test('toJson és el CreateIncidentDto', () {
    const stop = IncidentReport(
      type: IncidentType.delay,
      description: '  15 min de retard  ',
      stopId: 'st-1',
    );
    const line = IncidentReport(
      type: IncidentType.traffic,
      description: 'Retencions',
      routeId: 'rt-1',
    );

    expect(stop.toJson(), {
      'type': 'DELAY',
      'description': '15 min de retard',
      'stopId': 'st-1',
    });
    expect(line.toJson(), {
      'type': 'TRAFFIC',
      'description': 'Retencions',
      'routeId': 'rt-1',
    });
  });

  test('els tipus són els del backend', () {
    expect(IncidentType.values.map((type) => type.apiValue), [
      'DELAY',
      'SERVICE_CUT',
      'DETOUR',
      'TRAFFIC',
      'OTHER',
    ]);
    expect(IncidentType.values.map((type) => type.label), [
      'Retard',
      'Tall de servei',
      'Desviament',
      'Trànsit',
      'Altres',
    ]);
  });
}
