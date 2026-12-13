import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// «Servidor» de parades i sortides en memòria. Registra les peticions i es
/// pot aturar (`gate`) o fer fallar (`failing`) parada per parada.
class FakeStopsServer {
  FakeStopsServer() {
    client = MockClient(_handle);
  }

  late final MockClient client;

  /// Hora de les sortides: minuts a partir d'ara, per parada.
  final Map<String, List<int>> minutesByStop = {};

  /// Posicions de les sortides (per parada) que arriben cancel·lades.
  final Map<String, Set<int>> cancelled = {};

  /// Parades (id) que fallen amb un error 500.
  final Set<String> failing = {};

  /// Parades (id) les sortides de les quals arriben en temps real.
  final Set<String> realtime = {};

  /// Si hi ha una porta per a la parada, la resposta espera que s'obri.
  final Map<String, Completer<void>> gates = {};

  final List<String> requests = [];
  int inFlight = 0;
  int maxInFlight = 0;

  int count(String prefix) =>
      requests.where((path) => path.startsWith(prefix)).length;

  Future<http.Response> _handle(http.Request request) async {
    final path = request.url.path;
    requests.add(path);
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    try {
      final parts = path.split('/').where((part) => part.isNotEmpty).toList();
      final isGeometry = parts.last == 'geometry';
      // El traçat d'una línia s'atura o falla amb la clau «geometry».
      final stopId = isGeometry
          ? 'geometry'
          : (parts.length >= 3 ? parts[2] : '');
      await gates[stopId]?.future;
      // Cedeix el torn perquè la concurrència es pugui mesurar.
      await Future<void>.delayed(const Duration(milliseconds: 1));

      if (failing.contains(stopId)) return http.Response('error', 500);

      if (parts.first == 'stops') {
        return _json({
          'stopId': stopId,
          'agencyId': parts[1],
          'stopName': 'Parada $stopId',
          'geom': {
            'type': 'Point',
            'coordinates': [2.17, 41.38],
          },
          'lines': [
            {'routeId': 'r1', 'routeShortName': 'L1', 'routeColor': 0xE02B28FF},
            {'routeId': 'r2', 'routeShortName': 'L2', 'routeColor': 0x93308FFF},
          ],
        });
      }
      if (isGeometry) {
        return _json({
          'type': 'FeatureCollection',
          'features': [
            {
              'type': 'Feature',
              'geometry': {
                'type': 'LineString',
                'coordinates': [
                  [2.19, 41.45],
                  [2.18, 41.41],
                  [2.17, 41.38],
                ],
              },
              'properties': {
                'directionId': false,
                'tripHeadsign': 'Zona Universitària',
                'approximate': false,
              },
            },
          ],
        });
      }
      if (parts.first == 'lines') {
        return _json({
          'routeId': stopId,
          'agencyId': parts[1],
          'directions': [
            {
              'directionId': false,
              'tripHeadsign': 'Zona Universitària',
              'shapeId': null,
              'stops': [
                {
                  'stopName': 'Trinitat Nova',
                  'geom': {
                    'type': 'Point',
                    'coordinates': [2.19, 41.45],
                  },
                },
                {
                  'stopName': 'Catalunya',
                  'geom': {
                    'type': 'Point',
                    'coordinates': [2.17, 41.38],
                  },
                },
              ],
            },
          ],
        });
      }
      if (parts.first == 'departures') {
        final now = DateTime.now().toUtc();
        final minutes = minutesByStop[stopId] ?? const [3, 8, 15, 22];
        return _json({
          'departures': [
            for (var i = 0; i < minutes.length; i++)
              {
                'routeId': i.isEven ? 'r1' : 'r2',
                'headsign': 'Destí $i',
                'scheduledDeparture': now
                    .add(Duration(minutes: minutes[i], seconds: 30))
                    .toIso8601String(),
                if (realtime.contains(stopId))
                  'realtimeDeparture': now
                      .add(Duration(minutes: minutes[i], seconds: 30))
                      .toIso8601String(),
                'timeSource': realtime.contains(stopId)
                    ? 'REALTIME'
                    : 'SCHEDULED',
                'status': (cancelled[stopId]?.contains(i) ?? false)
                    ? 'CANCELLED'
                    : 'SCHEDULED',
              },
          ],
        });
      }
      return http.Response('not found', 404);
    } finally {
      inFlight--;
    }
  }

  http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}
