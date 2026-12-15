import 'dart:convert';
import 'dart:typed_data';

import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:app_mobilicat/features/profile/services/public_profile_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';

final Map<String, Object?> pau = {
  'userId': 'u2',
  'nickname': 'pau.bici',
  'preferredName': 'Pau',
  'bio': 'Sempre en bici',
  'birthDate': '2002-05-01',
  'reputation': {'points': 12, 'incidentsPublished': 3},
};

void main() {
  late List<String> calls;

  Future<PublicProfileApiService> service(
    Future<http.Response> Function(http.Request request) answer,
  ) async {
    calls = [];
    return PublicProfileApiService(
      session: await testSession(),
      client: MockClient((request) {
        calls.add('${request.method} ${request.url.path}');
        expect(request.headers['Authorization'], 'Bearer ${fakeJwt('u1')}');
        return answer(request);
      }),
    );
  }

  test('llegeix el perfil i la foto', () async {
    final api = await service(
      (request) async => request.url.path.endsWith('/avatar')
          ? http.Response.bytes([1, 2, 3], 200)
          : http.Response.bytes(utf8.encode(jsonEncode(pau)), 200),
    );

    final profile = await api.fetch('u2');

    expect(calls, ['GET /users/u2', 'GET /users/u2/avatar']);
    expect(profile.nickname, 'pau.bici');
    expect(profile.name, 'Pau');
    expect(profile.bio, 'Sempre en bici');
    expect(profile.birthday, DateTime(2002, 5));
    expect(profile.reputation?.level, ReputationLevel.contributor);
    expect(profile.picture, Uint8List.fromList([1, 2, 3]));
  });

  test('sense foto, nom ni bio', () async {
    final api = await service(
      (request) async => request.url.path.endsWith('/avatar')
          ? http.Response('', 404)
          : http.Response(
              jsonEncode({
                'userId': 'u2',
                'nickname': 'pau',
                'preferredName': '',
                'bio': null,
                'birthDate': null,
              }),
              200,
            ),
    );

    final profile = await api.fetch('u2');

    expect(profile.name, 'pau');
    expect(profile.bio, isNull);
    expect(profile.birthday, isNull);
    expect(profile.reputation, isNull);
    expect(profile.picture, isNull);
  });

  test('un usuari que ja no hi és', () async {
    final api = await service((_) async => http.Response('', 404));

    await expectLater(
      api.fetch('u2'),
      throwsA(
        isA<PublicProfileException>().having(
          (error) => error.message,
          'message',
          'Aquest usuari ja no existeix.',
        ),
      ),
    );
  });
}
