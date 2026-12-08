import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/services/occupancy_api_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _report = OccupancyReport(
  agencyId: 'tmb',
  routeId: 'r-v15',
  journeyId: 'j-1',
  vehicleId: 'v-7',
  level: OccupancyLevel.full,
);

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Backend fals de `/occupancy-reports`, amb o sense sessió.
Future<(OccupancyApiService, List<http.Request>)> _service(
  Future<http.Response> Function(http.Request) handler, {
  bool signedIn = true,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  final requests = <http.Request>[];
  final client = MockClient((request) {
    requests.add(request);
    return handler(request);
  });
  final session = SessionService(client: client);
  if (signedIn) {
    await session.signIn(accessToken: 'tok', refreshToken: 'ref');
  } else {
    await session.restore();
  }
  return (OccupancyApiService(client: client, session: session), requests);
}

Matcher _failsWith(OccupancyErrorKind kind) => throwsA(
  isA<OccupancyException>().having((error) => error.kind, 'kind', kind),
);

void main() {
  group('OccupancyApiService', () {
    test('POST /occupancy-reports amb el token i l’informe', () async {
      final (service, requests) = await _service(
        (_) async => _json({
          'level': 'FULL',
          'source': 'USERS',
          'reportCount': 4,
          'updatedAt': '2026-12-08T09:15:00Z',
        }, 201),
      );

      final estimate = await service.report(_report);

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/occupancy-reports');
      expect(request.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(request.body), _report.toJson());
      expect(estimate?.level, OccupancyLevel.full);
      expect(estimate?.reportCount, 4);
    });

    test('si el backend no retorna l’estimació, null', () async {
      final (service, _) = await _service((_) async => http.Response('', 201));

      expect(await service.report(_report), isNull);
    });

    test('sense sessió no fa cap petició', () async {
      final (service, requests) = await _service(
        (_) async => http.Response('', 201),
        signedIn: false,
      );

      await expectLater(
        service.report(_report),
        _failsWith(OccupancyErrorKind.sessionExpired),
      );
      expect(requests, isEmpty);
    });

    test('endpoint encara no desplegat: «encara no està disponible»', () async {
      final (service, _) = await _service(
        (_) async => _json({
          'message': 'Cannot POST /occupancy-reports',
          'error': 'Not Found',
          'statusCode': 404,
        }, 404),
      );

      await expectLater(
        service.report(_report),
        _failsWith(OccupancyErrorKind.notAvailable),
      );
    });

    test('viatge desconegut: ho diu', () async {
      final (service, _) = await _service(
        (_) async => _json({'message': 'Journey j-1 not found'}, 404),
      );

      await expectLater(
        service.report(_report),
        _failsWith(OccupancyErrorKind.unknownTrip),
      );
    });

    test('tradueix els altres errors', () async {
      for (final (status, kind) in [
        (400, OccupancyErrorKind.invalidRequest),
        (429, OccupancyErrorKind.tooSoon),
        (500, OccupancyErrorKind.server),
      ]) {
        final (service, _) = await _service(
          (_) async => http.Response('', status),
        );
        await expectLater(service.report(_report), _failsWith(kind));
      }
    });

    test('sense connexió', () async {
      final (service, _) = await _service(
        (_) async => throw http.ClientException('offline'),
      );

      await expectLater(
        service.report(_report),
        _failsWith(OccupancyErrorKind.connection),
      );
    });
  });
}
