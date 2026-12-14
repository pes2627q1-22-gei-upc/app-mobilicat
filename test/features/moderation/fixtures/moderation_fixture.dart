import 'dart:convert';

import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';

/// Resposta JSON de prova.
http.Response jsonResponse(Object body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response _defaultResponse(http.Request request) =>
    jsonResponse({}, request.method == 'GET' ? 503 : 201);

/// Store de moderació amb un backend fals que respon [respond] i guarda les
/// peticions a [requests]. Per defecte accepta les denúncies i no sap dir
/// l'estat del compte, que es queda com el test l'ha posat.
Future<ModerationStore> testModerationStore({
  http.Response Function(http.Request request)? respond,
  List<http.Request>? requests,
  bool signedIn = true,
}) async {
  final session = await testSession(signedIn: signedIn);
  final store = ModerationStore(
    service: ModerationApiService(
      client: MockClient((request) async {
        requests?.add(request);
        return (respond ?? _defaultResponse)(request);
      }),
      session: session,
    ),
    session: session,
  );
  addTearDown(store.dispose);
  return store;
}
