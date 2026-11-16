import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const Map<String, Object> _me = {
  'userId': 'u1',
  'nickname': 'anna',
  'email': 'anna@example.com',
  'preferredName': 'Anna',
  'isPremium': false,
  'walkingSpeed': 1.4,
  'bikingSpeed': 4.5,
};

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'old-access',
      'refresh_token': 'old-refresh',
    });
  });

  test('fetchMe envia el token d’accés', () async {
    late http.Request request;
    final service = AuthApiService(
      client: MockClient((req) async {
        request = req;
        return http.Response(jsonEncode(_me), 200);
      }),
    );

    final me = await service.fetchMe();

    expect(request.url.path, '/auth/me');
    expect(request.headers['Authorization'], 'Bearer old-access');
    expect(me['nickname'], 'anna');
  });

  test('fetchMe renova el token caducat i torna a provar', () async {
    final calls = <String>[];
    final service = AuthApiService(
      client: MockClient((req) async {
        calls.add('${req.method} ${req.url.path}');
        if (req.url.path == '/auth/refresh') {
          expect(jsonDecode(req.body), {'refreshToken': 'old-refresh'});
          return http.Response(
            jsonEncode({
              'accessToken': 'new-access',
              'refreshToken': 'new-refresh',
            }),
            200,
          );
        }
        final ok = req.headers['Authorization'] == 'Bearer new-access';
        return ok
            ? http.Response(jsonEncode(_me), 200)
            : http.Response('', 401);
      }),
    );

    final me = await service.fetchMe();

    expect(calls, ['GET /auth/me', 'POST /auth/refresh', 'GET /auth/me']);
    expect(me['email'], 'anna@example.com');
    expect(await AuthLocalStorage.getAccessToken(), 'new-access');
    expect(await AuthLocalStorage.getRefreshToken(), 'new-refresh');
  });

  test('fetchMe sense sessió vàlida llança SessionExpiredException', () async {
    final service = AuthApiService(
      client: MockClient((_) async => http.Response('', 401)),
    );

    expect(service.fetchMe(), throwsA(isA<SessionExpiredException>()));
  });

  test('logout revoca la sessió i esborra els tokens', () async {
    late http.Request request;
    final service = AuthApiService(
      client: MockClient((req) async {
        request = req;
        return http.Response('', 204);
      }),
    );

    await service.logout();

    expect(request.url.path, '/auth/logout');
    expect(jsonDecode(request.body), {'refreshToken': 'old-refresh'});
    expect(await AuthLocalStorage.hasSession(), isFalse);
  });

  test('logout sense connexió també esborra els tokens', () async {
    final service = AuthApiService(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );

    await service.logout();

    expect(await AuthLocalStorage.hasSession(), isFalse);
  });
}
