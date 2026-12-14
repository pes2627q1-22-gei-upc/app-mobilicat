import 'dart:convert';

import 'package:app_mobilicat/features/home/services/departure_advice_api_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const _origin = LatLng(41.4036, 2.1744);
const _destination = LatLng(41.3888, 2.113);

/// Una sortida com les de `GET /departure-advice`.
Map<String, Object?> _departure([Map<String, Object?> changes = const {}]) => {
  'leaveAt': '2026-12-15T07:31:00Z',
  'walkSeconds': 240,
  'walkDistanceMeters': 310,
  'departureTime': '2026-12-15T07:36:00Z',
  'scheduledDepartureTime': '2026-12-15T07:35:00Z',
  'arrivalTime': '2026-12-15T07:58:00Z',
  'stop': {'name': 'Sagrada Família', 'stopId': 's1', 'stationId': null},
  'transitMode': 'SUBWAY',
  'agencyId': 'a1',
  'routeId': 'r1',
  'lineShortName': 'L5',
  'lineLongName': "Cornellà Centre - Vall d'Hebron",
  'color': '#005A97',
  'textColor': '#FFFFFF',
  'headsign': 'Cornellà Centre',
  'realtime': true,
  'expectedDelay': null,
  ...changes,
};

http.Response _json(Object? body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: const {'content-type': 'application/json'},
);

DepartureAdviceApiService _service(MockClientHandler handler) =>
    DepartureAdviceApiService(client: MockClient(handler));

void main() {
  test("demana les sortides d'un punt a l'altre", () async {
    late Uri requested;
    await _service((request) async {
      requested = request.url;
      return _json({'departures': <Object>[]});
    }).fetch(origin: _origin, destination: _destination);

    expect(requested.path, '/departure-advice');
    expect(requested.queryParameters, {
      'from': '41.4036,2.1744',
      'to': '41.3888,2.113',
      'limit': '5',
    });
  });

  test('llegeix hores, línia i parada', () async {
    final advice = (await _service(
      (_) async => _json({
        'departures': [_departure()],
      }),
    ).fetch(origin: _origin, destination: _destination)).single;

    expect(advice.leaveAt, DateTime.utc(2026, 12, 15, 7, 31).toLocal());
    expect(
      advice.vehicleDeparture,
      DateTime.utc(2026, 12, 15, 7, 36).toLocal(),
    );
    expect(advice.lineName, 'L5');
    expect(advice.stopName, 'Sagrada Família');
    expect(advice.mode, LegMode.subway);
    expect(advice.lineColor, const Color(0xFF005A97));
    expect(advice.lineTextColor, const Color(0xFFFFFFFF));
    expect(advice.isRealtime, isTrue);
  });

  test('aguanta els camps buits i salta les sortides sense hora', () async {
    final advices = await _service(
      (_) async => _json({
        'departures': [
          _departure({
            'lineShortName': null,
            'color': null,
            'textColor': null,
            'transitMode': 'HOVERCRAFT',
            'stop': null,
          }),
          _departure({'leaveAt': null}),
          'res',
        ],
      }),
    ).fetch(origin: _origin, destination: _destination);

    final advice = advices.single;
    expect(advice.lineName, "Cornellà Centre - Vall d'Hebron");
    expect(advice.lineColor, isNull);
    expect(advice.mode, LegMode.bus);
    expect(advice.stopName, isEmpty);
  });

  for (final (status, kind) in [
    (404, ItinerariesErrorKind.notAvailable),
    (400, ItinerariesErrorKind.invalidRequest),
    (503, ItinerariesErrorKind.serviceUnavailable),
  ]) {
    test('un $status és un error $kind', () async {
      await expectLater(
        _service((_) async => _json({'message': 'error'}, status))
            .fetch(origin: _origin, destination: _destination),
        throwsA(
          isA<ItinerariesException>().having((e) => e.kind, 'kind', kind),
        ),
      );
    });
  }

  test('sense connexió és un error de connexió', () async {
    await expectLater(
      _service((_) async => throw http.ClientException('sense xarxa'))
          .fetch(origin: _origin, destination: _destination),
      throwsA(
        isA<ItinerariesException>().having(
          (e) => e.kind,
          'kind',
          ItinerariesErrorKind.connection,
        ),
      ),
    );
  });

  test('una resposta sense la llista no es confon amb cap sortida', () async {
    await expectLater(
      _service((_) async => _json({'ok': true}))
          .fetch(origin: _origin, destination: _destination),
      throwsFormatException,
    );
  });
}
