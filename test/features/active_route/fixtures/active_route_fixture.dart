import 'dart:convert';

import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:app_mobilicat/features/active_route/services/active_route_api_service.dart';
import 'package:app_mobilicat/features/active_route/services/alternative_route_finder.dart';
import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/services/trip_history_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Un trajecte amb la L3 i la L5, que surt d'aquí a [inMinutes].
Itinerary l3AndL5({
  int inMinutes = 5,
  String line = 'L3',
  String? secondLine = 'L5',
}) {
  final start = DateTime.now().toUtc().add(Duration(minutes: inMinutes));
  String at(int minutes) =>
      start.add(Duration(minutes: minutes)).toIso8601String();
  Map<String, dynamic> place(String name, double lat) => {
    'name': name,
    'stopId': 'stop-$name',
    'point': {
      'type': 'Point',
      'coordinates': [2.17, lat],
    },
  };
  Map<String, dynamic> transit(String line, String from, String to, int min) =>
      {
        'mode': 'PUBLIC_TRANSPORT',
        'transitMode': 'SUBWAY',
        'lineShortName': line,
        'routeId': 'route-$line',
        'startTime': at(min),
        'scheduledStartTime': at(min - 1),
        'endTime': at(min + 8),
        'from': place(from, 41.38),
        'to': place(to, 41.39),
        'intermediateStops': [
          place('Mig', 41.385),
          {...place('Nova', 41.386), 'stopId': null},
        ],
      };
  return parseRoute({
    'stretches': [
      {
        'mode': 'WALK',
        'startTime': at(0),
        'endTime': at(3),
        'from': place('Casa', 41.379),
        'to': place('Sants', 41.38),
      },
      transit(line, 'Sants', 'Diagonal', 4),
      if (secondLine != null) transit(secondLine, 'Diagonal', 'Clínic', 15),
    ],
  })!;
}

Map<String, dynamic> affectationJson({
  String id = 'delay:1',
  String type = 'DELAY',
  int sequence = 1,
  int? delaySeconds = 480,
  String? incidentType,
  bool isConfirmed = true,
  String? description,
}) => {
  'id': id,
  'type': type,
  'sequence': sequence,
  'lineName': 'L3',
  'delaySeconds': delaySeconds,
  'incidentType': incidentType,
  'isConfirmed': isConfirmed,
  'description': description,
};

class _FakeFinder extends AlternativeRouteFinder {
  _FakeFinder(this._backend);

  final FakeActiveRouteBackend _backend;

  @override
  Future<Itinerary?> find(ActiveRoute route) async {
    _backend.searches++;
    return _backend.alternative;
  }
}

class _FakeTripHistory extends Fake implements TripHistoryService {
  _FakeTripHistory(this._backend);

  final FakeActiveRouteBackend _backend;

  @override
  Future<void> recordStart(Itinerary itinerary) async =>
      _backend.recorded.add(itinerary);
}

/// Un `/me/active-route` de mentida.
class FakeActiveRouteBackend {
  String? id;
  int _ids = 0;
  int status = 200;
  List<Map<String, dynamic>> affectations = [];
  final List<String> calls = [];
  Map<String, dynamic>? lastBody;

  /// Els trajectes que s'han desat per a les recomanacions.
  final List<Itinerary> recorded = [];

  /// El que troba la cerca d'alternatives, i quantes vegades s'ha fet.
  Itinerary? alternative;
  int searches = 0;

  ActiveRouteStore store(
    SessionService session, {
    DateTime Function() clock = DateTime.now,
  }) => ActiveRouteStore(
    session: session,
    clock: clock,
    alternatives: _FakeFinder(this),
    tripHistory: _FakeTripHistory(this),
    api: ActiveRouteApiService(session: session, client: client),
  );

  late final http.Client client = MockClient((request) async {
    calls.add(request.method);
    if (status != 200) return http.Response('', status);
    switch (request.method) {
      case 'PUT':
        lastBody = jsonDecode(request.body) as Map<String, dynamic>;
        id = 'ruta-${++_ids}';
      case 'DELETE':
        id = null;
        return http.Response('', 204);
    }
    if (id == null) return http.Response('{}', 404);
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'activeRouteId': id,
          'destinationName': lastBody?['destinationName'] ?? 'Clínic',
          'startedAt': DateTime.now().toUtc().toIso8601String(),
          'endsAt':
              lastBody?['endsAt'] ?? DateTime.now().toUtc().toIso8601String(),
          'affectations': affectations,
        }),
      ),
      200,
    );
  });
}
