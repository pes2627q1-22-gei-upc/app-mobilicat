import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// «Servidor» amb l'estació Sicilia del Trambesòs, que té un andà per sentit
/// (`p1` i `p2`). Registra les peticions.
class FakeStationServer {
  FakeStationServer() {
    client = MockClient(_handle);
  }

  late final MockClient client;
  final List<Uri> requests = [];

  /// Camins que fallen amb un error 500.
  final Set<String> failing = {};

  int count(String path) => requests.where((uri) => uri.path == path).length;

  static const _platforms = {
    'p1': ('2033', 41.4010, 'Estació St.Adrià', [12, 2]),
    'p2': ('2133', 41.4012, 'Verdaguer', [7]),
  };

  Map<String, dynamic> _stop(String id) {
    final (sourceId, latitude, _, _) = _platforms[id]!;
    return {
      'stopId': id,
      'agencyId': 'tbs',
      'sourceId': sourceId,
      'stopName': 'Sicilia',
      'geom': {
        'type': 'Point',
        'coordinates': [2.18, latitude],
      },
    };
  }

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request.url);
    final path = request.url.path;
    if (failing.contains(path)) return http.Response('error', 500);

    final id = path.split('/').last;
    return switch (path) {
      '/providers' => _json({
        'tbs': {'sourceId': 'tbs:2'},
        'amb': {'sourceId': 'amb:44'},
      }),
      '/stops' => _json({
        'tbs': [_stop('p2'), _stop('p1')],
      }),
      _ when path.startsWith('/stops/tbs/') => _json({
        ..._stop(id),
        'lines': [
          {'routeId': 'r4', 'routeShortName': 'T4'},
          // Una línia que només para en un dels andens.
          if (id == 'p2') {'routeId': 'r3', 'routeShortName': 'T3'},
        ],
      }),
      _ when path.startsWith('/departures/tbs/') => _json({
        'departures': [
          for (final minutes in _platforms[id]!.$4)
            {
              'stopId': id,
              'journeyId': 'j-$id-$minutes',
              'routeId': id == 'p2' ? 'r3' : 'r4',
              'headsign': _platforms[id]!.$3,
              'scheduledDeparture': DateTime.now()
                  .toUtc()
                  .add(Duration(minutes: minutes, seconds: 30))
                  .toIso8601String(),
              'timeSource': 'SCHEDULED',
              'status': 'SCHEDULED',
            },
        ],
      }),
      _ => http.Response('not found', 404),
    };
  }

  http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}
