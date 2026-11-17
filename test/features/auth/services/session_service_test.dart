import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _tokens(String access, String refresh) => http.Response(
  jsonEncode({'accessToken': access, 'refreshToken': refresh}),
  200,
);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'old-access',
      'refresh_token': 'old-refresh',
    });
  });

  group('Recuperar la sessió', () {
    test('amb tokens desats, l’usuari continua connectat', () async {
      final session = SessionService(client: MockClient((_) async => _ok()));

      await session.restore();

      expect(session.isSignedIn, isTrue);
      expect(await session.accessToken, 'old-access');
    });

    test('sense tokens, no hi ha sessió', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final session = SessionService(client: MockClient((_) async => _ok()));

      await session.restore();

      expect(session.status, SessionStatus.signedOut);
    });

    test('en tancar i tornar a obrir l’app es manté la sessió', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final first = SessionService(client: MockClient((_) async => _ok()));
      await first.restore();
      await first.signIn(accessToken: 'a1', refreshToken: 'r1');

      // Una instància nova és com obrir l'app de nou.
      final reopened = SessionService(client: MockClient((_) async => _ok()));
      await reopened.restore();

      expect(reopened.isSignedIn, isTrue);
      expect(await reopened.accessToken, 'a1');
    });
  });

  group('Renovar el token', () {
    test('desa els tokens nous', () async {
      final session = SessionService(
        client: MockClient((request) async {
          expect(request.url.path, '/auth/refresh');
          expect(jsonDecode(request.body), {'refreshToken': 'old-refresh'});
          return _tokens('new-access', 'new-refresh');
        }),
      );
      await session.restore();

      expect(await session.refreshAccessToken(), 'new-access');
      expect(await AuthLocalStorage.getAccessToken(), 'new-access');
      expect(await AuthLocalStorage.getRefreshToken(), 'new-refresh');
      expect(session.isSignedIn, isTrue);
    });

    test('si el backend la rebutja, tanca la sessió i avisa', () async {
      final session = SessionService(
        client: MockClient((_) async => http.Response('', 401)),
      );
      await session.restore();
      var notified = 0;
      session.addListener(() => notified++);

      expect(await session.refreshAccessToken(), isNull);
      expect(session.isSignedIn, isFalse);
      expect(session.takeEndReason(), SessionEndReason.expired);
      expect(await AuthLocalStorage.hasSession(), isFalse);
      expect(notified, 1);
    });

    test('sense connexió no tanca la sessió', () async {
      final session = SessionService(
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      await session.restore();

      await expectLater(
        session.refreshAccessToken(),
        throwsA(isA<http.ClientException>()),
      );
      expect(session.isSignedIn, isTrue);
      expect(await AuthLocalStorage.getRefreshToken(), 'old-refresh');
    });

    test('diverses peticions amb 401 alhora fan una sola renovació', () async {
      var refreshCalls = 0;
      final release = Completer<void>();
      final session = SessionService(
        client: MockClient((request) async {
          refreshCalls++;
          await release.future;
          return _tokens('new-access', 'new-refresh');
        }),
      );
      await session.restore();

      final first = session.refreshAccessToken();
      final second = session.refreshAccessToken();
      release.complete();

      expect(await first, 'new-access');
      expect(await second, 'new-access');
      expect(refreshCalls, 1);
    });
  });

  test('amb el client autenticat, un 401 es resol sense que es noti', () async {
    final session = SessionService(
      client: MockClient((_) async => _tokens('new-access', 'new-refresh')),
    );
    await session.restore();

    final api = AuthenticatedClient(
      session,
      inner: MockClient((request) async {
        return request.headers['Authorization'] == 'Bearer new-access'
            ? http.Response('{"nickname":"anna"}', 200)
            : http.Response('', 401);
      }),
    );

    final response = await api.get(Uri.parse('https://api.test/auth/me'));

    expect(response.statusCode, 200);
    expect(session.isSignedIn, isTrue);
  });
}

http.Response _ok() => http.Response('', 200);
