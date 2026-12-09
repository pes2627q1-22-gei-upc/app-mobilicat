import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OccupancyLevel', () {
    test('llegeix els valors de l’API', () {
      expect(OccupancyLevel.fromApi('EMPTY'), OccupancyLevel.empty);
      expect(OccupancyLevel.fromApi('moderate'), OccupancyLevel.moderate);
      expect(OccupancyLevel.fromApi(' FULL '), OccupancyLevel.full);
      expect(OccupancyLevel.fromApi('PACKED'), isNull);
      expect(OccupancyLevel.fromApi(null), isNull);
    });

    test('té un nom en català per a cada nivell', () {
      expect(OccupancyLevel.values.map((level) => level.label), [
        'Buit',
        'Moderat',
        'Ple',
      ]);
    });
  });

  group('OccupancyEstimate', () {
    test('llegeix el camp occupancy', () {
      final estimate = OccupancyEstimate.tryParse({
        'level': 'FULL',
        'source': 'USERS',
        'reportCount': 3,
        'updatedAt': '2026-12-08T09:15:00Z',
      });

      expect(estimate, isNotNull);
      expect(estimate!.level, OccupancyLevel.full);
      expect(estimate.source, OccupancySource.users);
      expect(estimate.reportCount, 3);
      expect(estimate.updatedAt, DateTime.utc(2026, 12, 8, 9, 15).toLocal());
    });

    test('sense camp o amb un nivell desconegut, null', () {
      expect(OccupancyEstimate.tryParse(null), isNull);
      expect(OccupancyEstimate.tryParse({'level': 'PACKED'}), isNull);
      expect(OccupancyEstimate.tryParse('FULL'), isNull);
    });

    test('describe diu d’on surt l’estimació', () {
      final now = DateTime(2026, 12, 8, 9, 20);

      expect(
        OccupancyEstimate(
          level: OccupancyLevel.full,
          reportCount: 3,
          updatedAt: now.subtract(const Duration(minutes: 5)),
        ).describe(now),
        'Segons 3 usuaris · fa 5 min',
      );
      expect(
        OccupancyEstimate.ownReport(OccupancyLevel.empty, now).describe(now),
        'Segons 1 usuari · ara mateix',
      );
      expect(
        OccupancyEstimate(
          level: OccupancyLevel.moderate,
          source: OccupancySource.congestion,
          updatedAt: now,
        ).describe(now),
        'Estimat',
      );
    });
  });

  test('OccupancyReport envia els camps que espera el backend', () {
    const report = OccupancyReport(
      agencyId: 'tmb',
      routeId: 'r-v15',
      journeyId: 'j-1',
      stopId: 's-1',
      level: OccupancyLevel.moderate,
    );

    expect(report.toJson(), {
      'agencyId': 'tmb',
      'routeId': 'r-v15',
      'journeyId': 'j-1',
      'vehicleId': null,
      'stopId': 's-1',
      'level': 'MODERATE',
    });
  });

  group('ocupació a les dades del mapa', () {
    const occupancy = {
      'level': 'MODERATE',
      'source': 'COMBINED',
      'reportCount': 2,
      'updatedAt': '2026-12-08T09:15:00Z',
    };

    test('una sortida de GET /departures en porta l’ocupació', () {
      final arrival = LineArrival.fromJson({
        'routeId': 'r-v15',
        'journeyId': 'j-1',
        'headsign': 'Barceloneta',
        'occupancy': occupancy,
      });

      expect(arrival.occupancy?.level, OccupancyLevel.moderate);
      // copyWith (en posar el nom de la línia) la conserva.
      expect(arrival.copyWith(line: 'V15').occupancy?.reportCount, 2);
    });

    test('una sortida sense ocupació no en té', () {
      final arrival = LineArrival.fromJson({'headsign': 'Barceloneta'});

      expect(arrival.occupancy, isNull);
    });

    test('un vehicle de GET /vehicles en porta l’ocupació', () {
      final vehicle = Vehicle.tryParse({
        'vehicleId': 'v1',
        'agencyId': 'tmb',
        'position': {
          'type': 'Point',
          'coordinates': [2.17, 41.39],
        },
        'occupancy': occupancy,
      });

      expect(vehicle?.occupancy?.level, OccupancyLevel.moderate);
    });
  });
}
