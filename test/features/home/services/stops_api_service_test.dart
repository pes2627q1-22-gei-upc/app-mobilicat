import 'dart:convert';

import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'fetchArrivalsForStop crida /departures i resol el nom de la línia',
    () async {
      late Uri requested;
      final client = MockClient((request) async {
        requested = request.url;
        // Sense charset: els accents s'han de llegir igualment bé.
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'departures': [
                {
                  'routeId': 'route-l12',
                  'headsign': 'Sarrià',
                  'scheduledDeparture': '2026-11-16T15:00:00.000Z',
                  'realtimeDeparture': '2026-11-16T15:02:00.000Z',
                  'timeSource': 'REALTIME',
                  'status': 'SCHEDULED',
                },
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final service = StopsApiService(client: client);

      const stop = Stop(
        id: 'stop-1',
        name: 'Reina Elisenda',
        latitude: 41.39,
        longitude: 2.11,
        agencyId: 'agency-fgc',
        routeIds: {'L12': 'route-l12'},
      );

      final arrivals = await service.fetchArrivalsForStop(
        stop,
        routeId: 'route-l12',
      );

      expect(requested.path, '/departures/agency-fgc/stop-1');
      expect(requested.queryParameters['routeId'], 'route-l12');

      final arrival = arrivals.single;
      expect(arrival.line, 'L12');
      expect(arrival.destination, 'Sarrià');
      expect(arrival.delayMinutes, 2);
    },
  );

  test('fetchArrivalsForStop sense agència no fa cap petició', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{}', 200);
    });
    final service = StopsApiService(client: client);

    const stop = Stop(id: 's', name: 'Parada', latitude: 0, longitude: 0);

    expect(await service.fetchArrivalsForStop(stop), isEmpty);
    expect(calls, 0);
  });
}
