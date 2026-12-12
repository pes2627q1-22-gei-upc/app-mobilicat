import 'dart:convert';

import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';

/// Backend d'administració fals: respon a cada ruta amb [responses] i guarda
/// les peticions. Les rutes que no hi són responen una llista buida.
class FakeAdminBackend {
  FakeAdminBackend({this.role = 'ADMIN'});

  /// Rol del compte de la sessió (`GET /me`).
  String role;

  /// Per mètode i camí (`GET /admin/users`): el cos, o un codi d'error.
  final Map<String, Object> responses = {};

  final List<http.Request> requests = [];

  late final http.Client client = MockClient((request) async {
    requests.add(request);
    final key = '${request.method} ${request.url.path}';
    final response = responses[key];
    if (response is int) return http.Response('{}', response);
    if (response == null && request.method != 'GET') {
      return http.Response('', 204);
    }
    final body =
        response ??
        (request.url.path == '/me'
            ? {
                'userId': 'u1',
                'nickname': 'marta',
                'preferredName': 'Marta Vila',
                'role': role,
              }
            : {'items': <Object>[], 'total': 0});
    return http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });

  Future<AdminApiService> api({SessionService? session}) async =>
      AdminApiService(client: client, session: session ?? await testSession());

  /// Les peticions que no són lectures: `POST /admin/...`.
  List<http.Request> get actions => [
    for (final request in requests)
      if (request.method != 'GET') request,
  ];

  /// L'última lectura d'un camí.
  Uri lastRead(String path) =>
      requests.lastWhere((r) => r.method == 'GET' && r.url.path == path).url;
}

const Map<String, Object?> jordiRef = {
  'userId': 'u2',
  'nickname': 'jordi',
  'preferredName': 'Jordi Puig',
  'role': 'USER',
  'blocked': false,
};

Map<String, Object?> incidentJson({
  String id = 'i1',
  String status = 'ACTIVE',
  String description = 'El V15 va amb retard',
  String validation = 'UNCONFIRMED',
  String source = 'COMMUNITY',
}) => {
  'incidentId': id,
  'type': 'DELAY',
  'source': source,
  'validation': validation,
  'status': status,
  'description': description,
  'line': 'V15',
  'stop': 'Plaça Catalunya',
  'author': jordiRef,
  'startsAt': '2026-12-12T08:00:00.000Z',
  'endsAt': '2026-12-12T10:00:00.000Z',
  'createdAt': '2026-12-12T08:00:00.000Z',
};

/// Un missatge de xat denunciat dues vegades.
Map<String, Object?> reportedContentJson({
  bool exists = true,
  Map<String, Object?> author = jordiRef,
}) => {
  'targetType': 'CHAT_MESSAGE',
  'targetId': 'm1',
  'content': 'Compreu seguidors aquí',
  'exists': exists,
  'author': author,
  'line': 'V15',
  'status': 'PENDING',
  'reports': [
    {
      'reason': 'SPAM',
      'comment': 'Ho envia cada dia',
      'createdAt': '2026-12-12T08:02:00.000Z',
      'reporter': 'anna',
    },
    {
      'reason': 'SPAM',
      'createdAt': '2026-12-12T08:01:00.000Z',
      'reporter': 'pol',
    },
  ],
};

Map<String, Object?> userJson({bool blocked = false}) => {
  'userId': 'u2',
  'nickname': 'jordi',
  'preferredName': 'Jordi Puig',
  'email': 'jordi@example.com',
  'role': 'USER',
  'restriction': blocked ? {'reason': 'Spam', 'blockedUntil': null} : null,
  'removedContents': 0,
};

const Map<String, Object?> appealJson = {
  'appealId': 'a1',
  'status': 'PENDING',
  'message': 'Ha estat un malentès',
  'createdAt': '2026-12-12T08:00:00.000Z',
  'resolution': null,
  'user': jordiRef,
  'restriction': {'reason': 'Spam', 'blockedUntil': null},
};
