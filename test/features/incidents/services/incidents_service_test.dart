import 'dart:convert';

import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/model/incident_vote.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../moderation/fixtures/moderation_fixture.dart';
import '../../routes/fixtures/session_fixture.dart';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

const _report = IncidentReport(
  type: IncidentType.delay,
  description: 'Fa 15 minuts que no passa',
  stopId: 's1',
);

Map<String, Object?> _incidentJson(String id, {bool isMine = false}) => {
  'incidentId': id,
  'type': 'DELAY',
  'source': 'COMMUNITY',
  'status': 'ACTIVE',
  'stopId': 's1',
  'location': {
    'type': 'Point',
    'coordinates': [2.17, 41.38],
  },
  'description': 'Fa 15 minuts que no passa',
  'isMine': isMine,
  'votes': {'useful': 2, 'not_useful': 1},
  'my_vote': null,
};

Matcher _failsWith(IncidentsErrorKind kind) => throwsA(
  isA<IncidentsException>().having((error) => error.kind, 'kind', kind),
);

void main() {
  late List<http.Request> requests;

  Future<IncidentsService> service(
    Future<http.Response> Function(http.Request) handler, {
    bool signedIn = true,
  }) async {
    requests = [];
    return IncidentsService(
      client: MockClient((request) {
        requests.add(request);
        return handler(request);
      }),
      session: await testSession(signedIn: signedIn),
    );
  }

  group('consultar incidències', () {
    test('GET amb el filtre i, si hi ha sessió, el token', () async {
      final incidents = await service(
        (_) async => _json([_incidentJson('inc-1')]),
      );

      final result = await incidents.getStopIncidents('s1');

      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.url.path, '/incidents');
      expect(request.url.queryParameters, {'stopId': 's1'});
      expect(request.headers['Authorization'], startsWith('Bearer '));
      expect(result.single.votes.useful, 2);
      expect(incidents.knownIncidents.single.id, 'inc-1');
    });

    test('sense sessió també es poden consultar', () async {
      final incidents = await service(
        (_) async => _json([_incidentJson('inc-1')]),
        signedIn: false,
      );

      await incidents.getLineIncidents('r3');

      expect(requests.single.url.queryParameters, {'routeId': 'r3'});
      expect(requests.single.headers.containsKey('Authorization'), isFalse);
    });

    test('si el backend falla, error (sense cap còpia local)', () async {
      final incidents = await service(
        (_) async => _json({'message': 'Cannot GET /incidents'}, 404),
      );

      await expectLater(
        incidents.getStopIncidents('s1'),
        _failsWith(IncidentsErrorKind.notAvailable),
      );
      expect(incidents.knownIncidents, isEmpty);
    });

    test('sense connexió', () async {
      final incidents = await service(
        (_) async => throw http.ClientException('offline'),
      );

      await expectLater(
        incidents.getStopIncidents('s1'),
        _failsWith(IncidentsErrorKind.connection),
      );
    });
  });

  group('publicar incidències', () {
    test('POST amb el token i retorna la creada', () async {
      final incidents = await service(
        (_) async => _json(_incidentJson('inc-9', isMine: true), 201),
      );

      final created = await incidents.reportIncident(_report);

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/incidents');
      expect(request.headers['Authorization'], startsWith('Bearer '));
      expect(jsonDecode(request.body), _report.toJson());
      expect(created?.id, 'inc-9');
      expect(incidents.knownIncidents.single.isMine, isTrue);
    });

    test('si falla, error i no es desa enlloc', () async {
      final incidents = await service((_) async => http.Response('', 500));

      await expectLater(
        incidents.reportIncident(_report),
        _failsWith(IncidentsErrorKind.server),
      );
      expect(incidents.knownIncidents, isEmpty);
    });

    test('sense sessió no s’envia', () async {
      final incidents = await service(
        (_) async => http.Response('', 201),
        signedIn: false,
      );

      await expectLater(
        incidents.reportIncident(_report),
        _failsWith(IncidentsErrorKind.sessionExpired),
      );
      expect(requests, isEmpty);
    });
  });

  group('valorar incidències', () {
    test('PUT /api/incidents/{id}/vote amb el vot', () async {
      final incidents = await service(
        (_) async => _json({'useful': 3, 'not_useful': 1, 'my_vote': 'USEFUL'}),
      );

      final votes = await incidents.vote('inc-1', IncidentVote.useful);

      final request = requests.single;
      expect(request.method, 'PUT');
      expect(request.url.path, '/incidents/inc-1/vote');
      expect(jsonDecode(request.body), {'vote': 'USEFUL'});
      expect(
        votes,
        const IncidentVotes(
          useful: 3,
          notUseful: 1,
          myVote: IncidentVote.useful,
        ),
      );
    });

    test('treure el vot és un DELETE', () async {
      final incidents = await service((_) async => http.Response('', 204));

      final votes = await incidents.vote('inc-1', null);

      expect(requests.single.method, 'DELETE');
      expect(requests.single.url.path, '/incidents/inc-1/vote');
      expect(votes, isNull);
    });

    test('actualitza els vots de la incidència coneguda', () async {
      final incidents = await service(
        (request) async => request.method == 'GET'
            ? _json([_incidentJson('inc-1')])
            : _json({'useful': 3, 'not_useful': 1, 'my_vote': 'USEFUL'}),
      );

      await incidents.getStopIncidents('s1');
      await incidents.vote('inc-1', IncidentVote.useful);

      expect(incidents.knownIncidents.single.votes.useful, 3);
    });

    test('tradueix els errors', () async {
      for (final (response, kind) in [
        (
          _json({'message': 'Cannot PUT /incidents/inc-1/vote'}, 404),
          IncidentsErrorKind.notAvailable,
        ),
        (
          _json({'message': 'Incident inc-1 not found'}, 404),
          IncidentsErrorKind.notFound,
        ),
        (http.Response('', 403), IncidentsErrorKind.ownIncident),
        (http.Response('', 400), IncidentsErrorKind.invalidRequest),
      ]) {
        final incidents = await service((_) async => response);
        await expectLater(
          incidents.vote('inc-1', IncidentVote.notUseful),
          _failsWith(kind),
        );
      }
    });

    test('un compte bloquejat no pot votar i ho recorda (US #276)', () async {
      final previous = ModerationStore.instance;
      addTearDown(() => ModerationStore.instance = previous);
      SharedPreferences.setMockInitialValues({});
      final moderation = await testModerationStore();
      ModerationStore.instance = moderation;

      final incidents = await service(
        (_) async => _json({
          'statusCode': 403,
          'errorCode': 'account_blocked',
          'restriction': {'reason': 'Spam'},
        }, 403),
      );
      await expectLater(
        incidents.vote('inc-1', IncidentVote.useful),
        _failsWith(IncidentsErrorKind.accountBlocked),
      );
      expect(moderation.restriction?.reason, 'Spam');
    });

    test('sense sessió no s’envia', () async {
      final incidents = await service(
        (_) async => http.Response('', 200),
        signedIn: false,
      );

      await expectLater(
        incidents.vote('inc-1', IncidentVote.useful),
        _failsWith(IncidentsErrorKind.sessionExpired),
      );
      expect(requests, isEmpty);
    });
  });
}
