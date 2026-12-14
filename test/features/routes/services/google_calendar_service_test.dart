import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/services/google_calendar_api_service.dart';
import 'package:app_mobilicat/features/routes/services/google_calendar_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/google_calendar_fixture.dart';
import '../fixtures/session_fixture.dart';

void main() {
  late SessionService session;
  late FakeGoogleCalendarApi api;

  setUp(() async {
    session = await testSession();
    api = FakeGoogleCalendarApi(
      const GoogleCalendarStatus(available: true, connected: false),
    );
  });

  GoogleCalendarService serviceWith(Future<String?> Function() requestCode) {
    final service = GoogleCalendarService(
      session: session,
      api: api,
      requestCode: requestCode,
    );
    addTearDown(service.dispose);
    return service;
  }

  test('connecta, i un segon toc mentrestant no fa res', () async {
    final code = Completer<String?>();
    final service = serviceWith(() => code.future);

    final connecting = service.connect();
    expect(service.busy, isTrue);
    expect(await service.connect(), isFalse);
    code.complete('codi');

    expect(await connecting, isTrue);
    expect(service.busy, isFalse);
    expect(service.status.connected, isTrue);
    expect(api.codes, ['codi']);
  });

  test(
    'un error de Google es pot explicar i deixa tornar-ho a provar',
    () async {
      final service = serviceWith(() async => throw Exception('popup'));

      await expectLater(
        service.connect(),
        throwsA(
          isA<GoogleCalendarException>().having(
            (e) => e.kind,
            'kind',
            GoogleCalendarErrorKind.google,
          ),
        ),
      );
      expect(service.busy, isFalse);
    },
  );

  test('si no es pot saber l’estat, es manté el que hi havia', () async {
    final service = serviceWith(() async => 'codi');
    await service.connect();
    api.error = GoogleCalendarErrorKind.connection;

    await service.refresh();

    expect(service.status.connected, isTrue);
  });

  test('l’estat d’un compte no passa al següent', () async {
    final service = serviceWith(() async => 'codi');
    await service.connect();

    await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'ref');

    expect(service.status.connected, isFalse);
  });
}
