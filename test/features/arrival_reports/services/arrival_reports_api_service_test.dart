import 'dart:convert';

import 'package:app_mobilicat/features/arrival_reports/model/arrival_report.dart';
import 'package:app_mobilicat/features/arrival_reports/services/arrival_reports_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _request = ArrivalReportRequest(stopId: 'stop-1', routeId: 'route-1');

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Backend fals de `/arrival-reports`, amb o sense sessió.
Future<(ArrivalReportsApiService, List<http.Request>)> _service(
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
  return (ArrivalReportsApiService(client: client, session: session), requests);
}

Matcher _failsWith(ArrivalReportErrorKind kind) => throwsA(
  isA<ArrivalReportException>().having((error) => error.kind, 'kind', kind),
);

Future<void> _expectKind(
  http.Response response,
  ArrivalReportErrorKind kind,
) async {
  final (service, _) = await _service((_) async => response);
  await expectLater(service.report(_request), _failsWith(kind));
}

void main() {
  group('ArrivalReportsApiService', () {
    test('POST /arrival-reports amb el token i el cos', () async {
      final (service, requests) = await _service(
        (_) async => _json({
          'reportId': 'rep-1',
          'headsign': 'Igualada',
          'delaySeconds': 252,
          'status': 'PENDING',
        }, 201),
      );

      final result = await service.report(_request);

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/arrival-reports');
      expect(request.headers['Authorization'], 'Bearer tok');
      expect(request.headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(request.body), {
        'stopId': 'stop-1',
        'routeId': 'route-1',
      });
      expect(result.reportId, 'rep-1');
      expect(result.headsign, 'Igualada');
      expect(result.status, ArrivalReportStatus.pending);
    });

    test('envia directionId si es dona', () async {
      final (service, requests) = await _service(
        (_) async => _json({'status': 'PUBLISHED'}, 201),
      );

      await service.report(
        const ArrivalReportRequest(
          stopId: 'stop-1',
          routeId: 'route-1',
          directionId: true,
        ),
      );

      expect((jsonDecode(requests.single.body) as Map)['directionId'], true);
    });

    test('201 sense cos llegible: resultat buit, sense fallar', () async {
      final (service, _) = await _service((_) async => http.Response('', 201));

      final result = await service.report(_request);

      expect(result.status, isNull);
      expect(result.reportId, isNull);
    });

    test('sense sessió no fa cap petició', () async {
      final (service, requests) = await _service(
        (_) async => http.Response('', 201),
        signedIn: false,
      );

      await expectLater(
        service.report(_request),
        _failsWith(ArrivalReportErrorKind.sessionExpired),
      );
      expect(requests, isEmpty);
    });

    test('401: sessió caducada', () async {
      await _expectKind(
        http.Response('', 401),
        ArrivalReportErrorKind.sessionExpired,
      );
    });

    group('404', () {
      test('endpoint no desplegat (NestJS): no disponible', () async {
        await _expectKind(
          _json({
            'message': 'Cannot POST /arrival-reports',
            'error': 'Not Found',
            'statusCode': 404,
          }, 404),
          ArrivalReportErrorKind.notAvailable,
        );
      });

      test('sense cos: no disponible', () async {
        await _expectKind(
          http.Response('', 404),
          ArrivalReportErrorKind.notAvailable,
        );
      });

      test('parada desconeguda: ho diu', () async {
        await _expectKind(
          _json({'message': 'Stop stop-1 not found', 'statusCode': 404}, 404),
          ArrivalReportErrorKind.unknownTarget,
        );
      });

      test('línia desconeguda amb message en llista', () async {
        await _expectKind(
          _json({
            'message': ['Route route-1 not found'],
          }, 404),
          ArrivalReportErrorKind.unknownTarget,
        );
      });
    });

    group('422', () {
      test('NO_MATCHING_TRIP al code', () async {
        await _expectKind(
          _json({'code': 'NO_MATCHING_TRIP', 'message': 'No trip'}, 422),
          ArrivalReportErrorKind.noMatchingTrip,
        );
      });

      test('NO_MATCHING_TRIP al message', () async {
        await _expectKind(
          _json({'message': 'NO_MATCHING_TRIP'}, 422),
          ArrivalReportErrorKind.noMatchingTrip,
        );
      });

      test('operador no cobert', () async {
        await _expectKind(
          _json({'message': 'Agency is not covered yet'}, 422),
          ArrivalReportErrorKind.agencyNotCovered,
        );
      });

      test('la línia no para a la parada', () async {
        await _expectKind(
          _json({'message': 'Route does not call at this stop'}, 422),
          ArrivalReportErrorKind.routeNotAtStop,
        );
      });

      test('sense cos, també la línia que no para', () async {
        await _expectKind(
          http.Response('', 422),
          ArrivalReportErrorKind.routeNotAtStop,
        );
      });
    });

    group('errorCode', () {
      test('mana sobre el missatge i l’estat', () async {
        // El missatge suggereix un altre motiu: guanya l'errorCode.
        for (final (status, code, message, kind) in [
          (
            422,
            'route_not_at_stop',
            'Agency is not covered, NO_MATCHING_TRIP',
            ArrivalReportErrorKind.routeNotAtStop,
          ),
          (
            422,
            'agency_not_supported',
            'Route does not call at this stop',
            ArrivalReportErrorKind.agencyNotCovered,
          ),
          (
            422,
            'no_matching_trip',
            'Agency is not covered',
            ArrivalReportErrorKind.noMatchingTrip,
          ),
          (
            409,
            'already_reported',
            'Stop not found',
            ArrivalReportErrorKind.alreadyReported,
          ),
          (
            429,
            'rate_limited',
            'Route already reported',
            ArrivalReportErrorKind.tooSoon,
          ),
        ]) {
          await _expectKind(
            _json({
              'statusCode': status,
              'errorCode': code,
              'message': message,
            }, status),
            kind,
          );
        }
      });

      test('errorCode desconegut: cau a l’estat', () async {
        await _expectKind(
          _json({'errorCode': 'something_new', 'message': 'x'}, 409),
          ArrivalReportErrorKind.alreadyReported,
        );
      });
    });

    group('403 account_blocked', () {
      late ModerationStore previous;
      setUp(() {
        previous = ModerationStore.instance;
        ModerationStore.instance = ModerationStore();
      });
      tearDown(() => ModerationStore.instance = previous);

      test('error dedicat i marca el compte com a bloquejat', () async {
        await _expectKind(
          _json({
            'statusCode': 403,
            'errorCode': 'account_blocked',
            'message': 'Account blocked',
          }, 403),
          ArrivalReportErrorKind.accountBlocked,
        );
        expect(ModerationStore.instance.isBlocked, isTrue);
      });

      test('un 403 sense errorCode no és un bloqueig', () async {
        await _expectKind(
          _json({'statusCode': 403, 'message': 'Forbidden'}, 403),
          ArrivalReportErrorKind.server,
        );
        expect(ModerationStore.instance.isBlocked, isFalse);
      });
    });

    test('503 (planificador no disponible): error del servidor', () async {
      await _expectKind(
        _json({'statusCode': 503, 'message': 'OTP unreachable'}, 503),
        ArrivalReportErrorKind.server,
      );
    });

    test('tradueix els altres errors', () async {
      for (final (status, kind) in [
        (400, ArrivalReportErrorKind.invalidRequest),
        (409, ArrivalReportErrorKind.alreadyReported),
        (429, ArrivalReportErrorKind.tooSoon),
        (500, ArrivalReportErrorKind.server),
        (503, ArrivalReportErrorKind.server),
      ]) {
        await _expectKind(http.Response('', status), kind);
      }
    });

    test('sense connexió', () async {
      final (service, _) = await _service(
        (_) async => throw http.ClientException('offline'),
      );

      await expectLater(
        service.report(_request),
        _failsWith(ArrivalReportErrorKind.connection),
      );
    });

    test('cada error té missatge', () {
      for (final kind in ArrivalReportErrorKind.values) {
        expect(ArrivalReportException(kind).message, isNotEmpty);
      }
    });
  });
}
