import 'dart:convert';
import 'dart:typed_data';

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

    expect(request.url.path, '/me');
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

    expect(calls, ['GET /me', 'POST /auth/refresh', 'GET /me']);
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

  group('perfil', () {
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);

    test('updateMe envia només els canvis amb PATCH /me', () async {
      late http.Request request;
      final (service, _) = await _service((req) async {
        request = req;
        return http.Response(
          jsonEncode({..._me, 'bio': 'Hola', 'birthDate': null}),
          200,
        );
      });

      final account = await service.updateMe({
        'bio': 'Hola',
        'birthDate': null,
      });

      expect(request.method, 'PATCH');
      expect(request.url.path, '/me');
      expect(request.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(request.body), {'bio': 'Hola', 'birthDate': null});
      expect(account['bio'], 'Hola');
    });

    test('updateMe diu quin camp ja està en ús', () async {
      Future<ProfileUpdateException> conflict(String message) async {
        final (service, _) = await _service(
          (_) async => http.Response(
            jsonEncode({
              'message': message,
              'error': 'Conflict',
              'statusCode': 409,
            }),
            409,
          ),
        );
        try {
          await service.updateMe({'nickname': 'pau'});
        } on ProfileUpdateException catch (error) {
          return error;
        }
        fail('No ha llançat ProfileUpdateException');
      }

      final nickname = await conflict('Nickname already in use');
      expect(nickname.field, ProfileField.nickname);
      expect(nickname.message, 'Aquest nom d’usuari ja està en ús.');

      final email = await conflict('Email already in use');
      expect(email.field, ProfileField.email);
      expect(email.message, 'Aquest correu ja està en ús.');
    });

    test('updateMe amb dades no vàlides', () async {
      final (service, _) = await _service(
        (_) async => http.Response('{"message":["bio too long"]}', 400),
      );

      await expectLater(
        service.updateMe({'bio': 'x'}),
        throwsA(
          isA<ProfileUpdateException>()
              .having((e) => e.field, 'field', isNull)
              .having((e) => e.message, 'message', 'Hi ha dades no vàlides.'),
        ),
      );
    });

    test('fetchAvatar retorna la imatge, o null si no en té', () async {
      final paths = <String>[];
      final (service, _) = await _service((req) async {
        paths.add(req.url.path);
        return req.url.path == '/users/u1/avatar'
            ? http.Response.bytes(jpeg, 200)
            : http.Response('', 404);
      });

      expect(await service.fetchAvatar('u1'), jpeg);
      expect(await service.fetchAvatar('u2'), isNull);
      expect(paths, ['/users/u1/avatar', '/users/u2/avatar']);
    });

    test('uploadAvatar envia la imatge amb el seu tipus', () async {
      late http.Request request;
      final (service, _) = await _service((req) async {
        request = req;
        return http.Response('', 204);
      });

      await service.uploadAvatar(jpeg);

      expect(request.method, 'PUT');
      expect(request.url.path, '/me/avatar');
      expect(request.headers['Content-Type'], 'image/jpeg');
      expect(request.bodyBytes, jpeg);
    });

    test(
      'uploadAvatar torna a enviar la imatge després de renovar el token',
      () async {
        final bodies = <List<int>>[];
        final (service, _) = await _service((req) async {
          if (req.url.path == '/auth/refresh') {
            return http.Response(
              jsonEncode({'accessToken': 'new-access', 'refreshToken': 'r2'}),
              200,
            );
          }
          bodies.add(req.bodyBytes);
          final ok = req.headers['Authorization'] == 'Bearer new-access';
          return http.Response('', ok ? 204 : 401);
        });

        await service.uploadAvatar(jpeg);

        expect(bodies, [jpeg, jpeg]);
      },
    );

    test('uploadAvatar no envia res que no sigui una imatge', () async {
      var calls = 0;
      final (service, _) = await _service((_) async {
        calls++;
        return http.Response('', 204);
      });

      await expectLater(
        service.uploadAvatar(Uint8List.fromList(utf8.encode('hola'))),
        throwsA(isA<ProfileUpdateException>()),
      );
      expect(calls, 0);
    });

    test('uploadAvatar avisa si la foto és massa gran', () async {
      final (service, _) = await _service(
        (_) async => http.Response('{"statusCode":413}', 413),
      );

      await expectLater(
        service.uploadAvatar(jpeg),
        throwsA(
          isA<ProfileUpdateException>().having(
            (e) => e.message,
            'message',
            'La foto és massa gran.',
          ),
        ),
      );
    });

    test('deleteAvatar crida DELETE /me/avatar', () async {
      late http.Request request;
      final (service, _) = await _service((req) async {
        request = req;
        return http.Response('', 204);
      });

      await service.deleteAvatar();

      expect(request.method, 'DELETE');
      expect(request.url.path, '/me/avatar');
    });

    test('deleteAccount crida DELETE /me i tanca la sessió', () async {
      final calls = <String>[];
      final (service, session) = await _service((req) async {
        calls.add('${req.method} ${req.url.path}');
        return http.Response('', 204);
      });

      await service.deleteAccount();

      expect(calls, ['DELETE /me', 'POST /auth/logout']);
      expect(session.isSignedIn, isFalse);
    });

    test('exportUserData crida GET /me/export-data', () async {
      late http.Request request;
      final (service, _) = await _service((req) async {
        request = req;
        return http.Response(jsonEncode({'profile': _me}), 200);
      });

      final data = await service.exportUserData();

      expect(request.url.path, '/me/export-data');
      expect(data['profile'], _me);
    });
  });

  test('imageContentType reconeix JPEG, PNG i WebP', () {
    Uint8List bytes(List<int> values) => Uint8List.fromList(values);

    expect(imageContentType(bytes([0xFF, 0xD8, 0xFF, 0xDB])), 'image/jpeg');
    expect(
      imageContentType(bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])),
      'image/png',
    );
    expect(
      imageContentType(
        bytes([...ascii.encode('RIFF'), 0, 0, 0, 0, ...ascii.encode('WEBP')]),
      ),
      'image/webp',
    );
    expect(imageContentType(bytes(ascii.encode('GIF89a'))), isNull);
    expect(imageContentType(bytes([])), isNull);
  });
}
