import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/services/google_calendar_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../fixtures/session_fixture.dart';

void main() {
  late http.Request sent;

  Future<GoogleCalendarApiService> serviceWith(
    http.Response response, {
    bool signedIn = true,
  }) async => GoogleCalendarApiService(
    client: MockClient((request) async {
      sent = request;
      return response;
    }),
    session: await testSession(signedIn: signedIn),
  );

  Matcher failsWith(GoogleCalendarErrorKind kind) => throwsA(
    isA<GoogleCalendarException>().having((e) => e.kind, 'kind', kind),
  );

  test('llegeix l’estat', () async {
    final service = await serviceWith(
      http.Response(
        '{"available":true,"connected":true,"account":"marta@example.com"}',
        200,
      ),
    );

    final status = await service.fetchStatus();

    expect(sent.method, 'GET');
    expect(sent.url.path, endsWith('/me/google-calendar'));
    expect(sent.headers['Authorization'], startsWith('Bearer '));
    expect(status.available, isTrue);
    expect(status.connected, isTrue);
    expect(status.account, 'marta@example.com');
  });

  test('connecta amb el codi i la plataforma', () async {
    final service = await serviceWith(
      http.Response('{"available":true,"connected":true,"account":null}', 200),
    );

    final status = await service.connect('codi');

    expect(sent.method, 'PUT');
    expect(jsonDecode(sent.body), {'code': 'codi', 'platform': 'ANDROID'});
    expect(status.connected, isTrue);
    expect(status.account, isNull);
  });

  test('desconnecta', () async {
    final service = await serviceWith(http.Response('', 204));

    await service.disconnect();

    expect(sent.method, 'DELETE');
  });

  for (final (status, kind) in [
    (400, GoogleCalendarErrorKind.google),
    (403, GoogleCalendarErrorKind.accessDenied),
    (503, GoogleCalendarErrorKind.server),
  ]) {
    test('un $status és $kind', () async {
      final service = await serviceWith(http.Response('{}', status));

      await expectLater(service.connect('codi'), failsWith(kind));
    });
  }

  for (final (refresh, kind) in [
    (401, GoogleCalendarErrorKind.sessionExpired),
    (503, GoogleCalendarErrorKind.connection),
  ]) {
    test('un 401 és $kind si renovar la sessió dona $refresh', () async {
      await testSession();
      final session = SessionService(
        client: MockClient((_) async => http.Response('', refresh)),
      );
      await session.signIn(accessToken: fakeJwt('u1'), refreshToken: 'ref');
      final service = GoogleCalendarApiService(
        client: MockClient((_) async => http.Response('', 401)),
        session: session,
      );

      await expectLater(service.fetchStatus(), failsWith(kind));
    });
  }

  test('una resposta que no és JSON és un error del servidor', () async {
    final service = await serviceWith(http.Response('<html>', 200));

    await expectLater(
      service.fetchStatus(),
      failsWith(GoogleCalendarErrorKind.server),
    );
  });

  test('sense sessió o sense connexió no arriba al backend', () async {
    final signedOut = await serviceWith(
      http.Response('{}', 200),
      signedIn: false,
    );
    await expectLater(
      signedOut.fetchStatus(),
      failsWith(GoogleCalendarErrorKind.sessionExpired),
    );

    final offline = GoogleCalendarApiService(
      client: MockClient((_) async => throw http.ClientException('offline')),
      session: await testSession(),
    );
    await expectLater(
      offline.fetchStatus(),
      failsWith(GoogleCalendarErrorKind.connection),
    );
  });
}
