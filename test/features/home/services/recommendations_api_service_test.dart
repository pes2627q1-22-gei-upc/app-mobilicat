import 'dart:convert';

import 'package:app_mobilicat/features/home/services/recommendations_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../widgets/recommendation_samples.dart';

/// `GET /users/me/recommendations`: mai no falla, només «cap recomanació».
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<RecommendationsApiService> service(
    Future<http.Response> Function(http.Request request) handler,
  ) async {
    final session = await testSession();
    return RecommendationsApiService(
      client: MockClient(handler),
      session: session,
    );
  }

  test('llegeix les recomanacions i envia el token', () async {
    http.Request? seen;
    final api = await service((request) async {
      seen = request;
      // Com el backend: JSON en UTF-8 (amb «Plaça Catalunya»).
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'recommendations': [
              sampleRecommendation().toJson(),
              {'id': 'trencada'},
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final result = await api.fetch();

    expect(result.map((r) => r.id), ['rec_42']);
    expect(result.single.destination.label, 'Campus Nord');
    expect(seen!.method, 'GET');
    expect(seen!.url.path, endsWith('/users/me/recommendations'));
    expect(seen!.headers['Authorization'], 'Bearer ${fakeJwt('u1')}');
  });

  test('un 404 de Nest («Cannot GET») vol dir cap recomanació', () async {
    final api = await service(
      (_) async => http.Response(
        jsonEncode({
          'message': 'Cannot GET /users/me/recommendations',
          'error': 'Not Found',
          'statusCode': 404,
        }),
        404,
      ),
    );
    expect(await api.fetch(), isEmpty);
  });

  test('qualsevol altre 404 també', () async {
    final api = await service((_) async => http.Response('', 404));
    expect(await api.fetch(), isEmpty);
  });

  test('un error del servidor vol dir cap recomanació', () async {
    final api = await service((_) async => http.Response('boom', 500));
    expect(await api.fetch(), isEmpty);
  });

  test('sense xarxa vol dir cap recomanació', () async {
    final api = await service(
      (_) async => throw http.ClientException('sense xarxa'),
    );
    expect(await api.fetch(), isEmpty);
  });

  test('un JSON il·legible o d’una altra forma, també', () async {
    for (final body in ['no és json', '{"recommendations": 3}', '"hola"']) {
      final api = await service((_) async => http.Response(body, 200));
      expect(await api.fetch(), isEmpty, reason: body);
    }
  });
}
