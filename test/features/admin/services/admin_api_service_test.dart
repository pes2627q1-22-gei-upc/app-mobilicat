import 'dart:convert';

import 'package:app_mobilicat/features/admin/model/admin_models.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/fake_admin_backend.dart';

void main() {
  late FakeAdminBackend backend;
  late AdminApiService api;

  setUp(() async {
    backend = FakeAdminBackend();
    api = await backend.api();
  });

  Map<String, dynamic> lastBody() =>
      jsonDecode(backend.actions.last.body) as Map<String, dynamic>;

  test('totes les peticions porten el token de la sessió', () async {
    await api.fetchSummary();
    expect(
      backend.requests.single.headers['Authorization'],
      startsWith('Bearer '),
    );
  });

  test('llegeix les denúncies agrupades', () async {
    backend.responses['GET /admin/reports'] = {
      'total': 41,
      'items': [
        {
          'targetType': 'INCIDENT',
          'targetId': 'i1',
          'content': 'Mentida',
          'exists': false,
          'author': jordiRef,
          'line': 'V15',
          'status': 'RESOLVED',
          'resolvedAt': '2026-12-12T09:00:00.000Z',
          'resolvedBy': 'marta',
          'reports': [
            {'reason': 'SPAM', 'createdAt': '2026-12-12T08:03:00.000Z'},
            {
              'reason': 'MISINFORMATION',
              'comment': 'No és veritat',
              'createdAt': '2026-12-12T08:02:00.000Z',
              'reporter': 'anna',
            },
            {
              'reason': 'MISINFORMATION',
              'createdAt': '2026-12-12T08:01:00.000Z',
            },
          ],
        },
      ],
    };
    final page = await api.fetchReports(
      status: AdminReportStatus.resolved,
      page: 3,
    );
    expect(backend.lastRead('/admin/reports').queryParameters, {
      'status': 'RESOLVED',
      'page': '3',
      'limit': '20',
    });
    expect(page.total, 41);
    final content = page.items.single;
    expect(content.type, ReportTargetType.incident);
    expect(content.exists, isFalse);
    expect(content.author!.nickname, 'jordi');
    expect(content.resolvedBy, 'marta');
    expect(content.reasons.map((entry) => (entry.key, entry.value)), [
      (ReportReason.misinformation, 2),
      (ReportReason.spam, 1),
    ]);

    await api.resolveReports(content, remove: true);
    expect(backend.actions.last.url.path, '/admin/reports/resolve');
    expect(lastBody(), {
      'targetType': 'INCIDENT',
      'targetId': 'i1',
      'decision': 'REMOVE',
    });
    await api.resolveReports(content, remove: false);
    expect(lastBody()['decision'], 'KEEP');
  });

  test('bloqueja i desbloqueja comptes', () async {
    await api.blockUser(
      'u2',
      reason: 'Spam',
      until: DateTime.utc(2026, 12, 20, 10),
    );
    expect(backend.actions.last.method, 'POST');
    expect(backend.actions.last.url.path, '/admin/users/u2/block');
    expect(lastBody(), {
      'reason': 'Spam',
      'blockedUntil': '2026-12-20T10:00:00.000Z',
    });

    await api.blockUser('u2');
    expect(lastBody(), isEmpty);

    await api.unblockUser('u2');
    expect(backend.actions.last.method, 'DELETE');
    expect(backend.actions.last.url.path, '/admin/users/u2/block');
  });

  test('només envia els filtres que s’han triat', () async {
    await api.fetchUsers(page: 1);
    expect(backend.lastRead('/admin/users').queryParameters, {
      'page': '1',
      'limit': '20',
    });
    await api.fetchUsers(page: 1, search: 'a&b', onlyBlocked: true);
    expect(backend.lastRead('/admin/users').queryParameters, {
      'search': 'a&b',
      'blocked': 'true',
      'page': '1',
      'limit': '20',
    });
  });

  test('llegeix les incidències', () async {
    backend.responses['GET /admin/incidents'] = {
      'total': 1,
      'items': [incidentJson()],
    };
    final page = await api.fetchIncidents(
      status: IncidentStatus.active,
      page: 1,
    );
    final incident = page.items.single;
    expect(incident.type, IncidentType.delay);
    expect(incident.stop, 'Plaça Catalunya');
    expect(incident.startsAt!.toUtc(), DateTime.utc(2026, 12, 12, 8));
  });

  for (final (status, kind) in [
    (403, AdminErrorKind.forbidden),
    (404, AdminErrorKind.alreadyDone),
    (409, AdminErrorKind.alreadyDone),
    (400, AdminErrorKind.invalidRequest),
    (500, AdminErrorKind.server),
  ]) {
    test('un $status és ${kind.name}', () async {
      backend.responses['POST /admin/incidents/i1/close'] = status;
      await expectLater(
        api.closeIncident('i1'),
        throwsA(isA<AdminException>().having((e) => e.kind, 'kind', kind)),
      );
    });
  }

  test('sense connexió', () async {
    final offline = AdminApiService(
      client: MockClient((_) => throw http.ClientException('offline')),
      session: await testSession(),
    );
    await expectLater(
      offline.fetchSummary(),
      throwsA(
        isA<AdminException>().having(
          (e) => e.kind,
          'kind',
          AdminErrorKind.connection,
        ),
      ),
    );
  });
}
