import 'dart:convert';

import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

Map<String, dynamic> _stop(String name, double lat, double lon) => {
  'stopName': name,
  'geom': {
    'type': 'Point',
    'coordinates': [lon, lat],
  },
};

/// Resposta de GET /lines/{agencyId}/{routeId}: sense shapeId, com ara.
final Map<String, dynamic> _lineDetail = {
  'routeId': 'r3',
  'routeShortName': 'L3',
  'routeColor': 0x1EB53AFF,
  'directions': [
    {
      'directionId': false,
      'tripHeadsign': 'Trinitat Nova',
      'shapeId': null,
      'stops': [
        _stop('Zona Universitària', 41.3841, 2.1112),
        _stop('Palau Reial', 41.3866, 2.1170),
        _stop('Maria Cristina', 41.3878, 2.1258),
      ],
    },
    {
      'directionId': true,
      'tripHeadsign': 'Zona Universitària',
      'shapeId': null,
      'stops': [
        _stop('Maria Cristina', 41.3878, 2.1258),
        _stop('Zona Universitària', 41.3841, 2.1112),
      ],
    },
  ],
};

void main() {
  testWidgets('la fitxa de línia dibuixa el sentit amb les seves parades', (
    tester,
  ) async {
    final requested = <String>[];
    final api = StopsApiService(
      client: MockClient((request) async {
        requested.add(request.url.path);
        return http.Response.bytes(
          utf8.encode(jsonEncode(_lineDetail)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(api.dispose);

    final loaded = <(LineDirection, List<LatLng>)>[];
    const stop = Stop(
      id: 's1',
      name: 'Palau Reial',
      latitude: 41.3866,
      longitude: 2.1170,
      agencyId: 'tmb',
      routeIds: {'L3': 'r3'},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LineDetailSheetContent(
            scrollController: ScrollController(),
            stop: stop,
            lineName: 'L3',
            lineColor: Colors.green,
            isBus: false,
            lineArrivals: const [],
            linePunctuality: const LinePunctuality(line: 'L3', days: []),
            initialDirections: const [],
            stopsApiService: api,
            onBackPressed: () {},
            onDirectionLoaded: (direction, path) =>
                loaded.add((direction, path)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requested, ['/lines/tmb/r3']);

    // Sense /paths, el traçat uneix les parades en ordre.
    final (direction, path) = loaded.single;
    expect(direction.destinationName, 'Trinitat Nova');
    expect(direction.stopPoints, hasLength(3));
    expect(path, direction.stopPoints);
    expect(path.first, const LatLng(41.3841, 2.1112));
  });
}
