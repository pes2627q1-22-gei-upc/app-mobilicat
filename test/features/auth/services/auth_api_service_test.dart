import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const Map<String, Object> _me = {
  'userId': 'u1',
  'nickname': 'anna',
  'email': 'anna@example.com',
  'preferredName': 'Anna',
};

/// Servei amb una sessió pròpia (no la global) i un backend simulat.
Future<(AuthApiService, SessionService)> _service(
  MockClientHandler handler,
) async {
  final client = MockClient(handler);
  final session = SessionService(client: client);
  await session.restore();
  return (AuthApiService(client: client, session: session), session);
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'old-access',
      'refresh_token': 'old-refresh',
    });
  });

  test('login desa els tokens i inicia la sessió', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final (service, session) = await _service((request) async {
      expect(request.url.path, '/auth/login');
      return http.Response(
        jsonEncode({'accessToken': 'a1', 'refreshToken': 'r1'}),
        200,
      );
    });

    await service.login(identifier: 'anna', password: 'secret123');

    expect(session.isSignedIn, isTrue);
    expect(await AuthLocalStorage.getAccessToken(), 'a1');
    expect(await AuthLocalStorage.getRefreshToken(), 'r1');
  });

  group('sense connexió, un missatge per a l’usuari', () {
    // El que mostren les pantalles: el missatge sense "Exception: "
    final connectionError = throwsA(
      predicate(
        (error) =>
            error.toString() ==
            'Exception: No s’ha pogut connectar amb el servidor.',
      ),
    );

    Future<AuthApiService> offline() async {
      final (service, _) = await _service(
        // El que llança el client HTTP al navegador si CORS bloqueja la crida
        (_) async => throw http.ClientException('Failed to fetch'),
      );
      return service;
    }

    test('login', () async {
      final service = await offline();
      await expectLater(
        service.login(identifier: 'anna', password: 'secret123'),
        connectionError,
      );
    });

    test('registre', () async {
      final service = await offline();
      await expectLater(
        service.register(
          nickname: 'anna',
          email: 'anna@example.com',
          password: 'secret123',
        ),
        connectionError,
      );
    });

    test('Google', () async {
      final service = await offline();
      await expectLater(
        service.loginWithGoogle(idToken: 'a.b.c'),
        connectionError,
      );
    });
  });

  test('fetchMe envia el token d’accés', () async {
    late http.Request request;
    final (service, _) = await _service((req) async {
      request = req;
      return http.Response(jsonEncode(_me), 200);
    });

    final me = await service.fetchMe();

    expect(request.url.path, '/auth/me');
    expect(request.headers['Authorization'], 'Bearer old-access');
    expect(me['nickname'], 'anna');
  });

  test('fetchMe renova el token caducat sense que es noti', () async {
    final calls = <String>[];
    final (service, session) = await _service((req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.url.path == '/auth/refresh') {
        return http.Response(
          jsonEncode({'accessToken': 'new-access', 'refreshToken': 'r2'}),
          200,
        );
      }
      final ok = req.headers['Authorization'] == 'Bearer new-access';
      return ok ? http.Response(jsonEncode(_me), 200) : http.Response('', 401);
    });

    final me = await service.fetchMe();

    expect(calls, ['GET /auth/me', 'POST /auth/refresh', 'GET /auth/me']);
    expect(me['email'], 'anna@example.com');
    expect(session.isSignedIn, isTrue);
  });

  test(
    'fetchMe amb la sessió caducada llança SessionExpiredException',
    () async {
      final (service, session) = await _service(
        (_) async => http.Response('', 401),
      );

      await expectLater(
        service.fetchMe(),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(session.isSignedIn, isFalse);
    },
  );

  test('logout revoca la sessió i esborra els tokens', () async {
    late http.Request request;
    final (service, session) = await _service((req) async {
      request = req;
      return http.Response('', 204);
    });

    await service.logout();

    expect(request.url.path, '/auth/logout');
    expect(jsonDecode(request.body), {'refreshToken': 'old-refresh'});
    expect(session.isSignedIn, isFalse);
    expect(await AuthLocalStorage.hasSession(), isFalse);
  });

  test('logout sense connexió també esborra els tokens', () async {
    final (service, session) = await _service(
      (_) async => throw http.ClientException('offline'),
    );

    await service.logout();

    expect(session.isSignedIn, isFalse);
    expect(await AuthLocalStorage.hasSession(), isFalse);
  });
}
