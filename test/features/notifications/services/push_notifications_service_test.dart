import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/notifications/services/devices_api_service.dart';
import 'package:app_mobilicat/features/notifications/services/push_messaging.dart';
import 'package:app_mobilicat/features/notifications/services/push_notifications_service.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../active_route/fixtures/active_route_fixture.dart';
import '../../routes/fixtures/session_fixture.dart';

class _FakeMessaging implements PushMessaging {
  String? token = 'tok:1';
  int permissionRequests = 0;
  int deletedTokens = 0;
  final refreshes = StreamController<void>.broadcast();
  final notices = StreamController<PushNotice>.broadcast();

  @override
  Future<void> requestPermission() async => permissionRequests++;

  @override
  Future<String?> getToken() async => token;

  @override
  Future<void> deleteToken() async => deletedTokens++;

  @override
  Stream<void> get onTokenRefresh => refreshes.stream;

  @override
  Stream<PushNotice> get onForegroundNotice => notices.stream;

  final opened = StreamController<Map<String, dynamic>>.broadcast();
  Map<String, dynamic>? initialData;

  @override
  Stream<Map<String, dynamic>> get onOpened => opened.stream;

  @override
  Future<Map<String, dynamic>?> takeInitialData() async => initialData;
}

void main() {
  late _FakeMessaging messaging;
  late SessionService session;
  late SettingsViewModel settings;
  late PushNotificationsService push;
  late List<String> calls;
  late List<PushNotice> shown;
  late FakeActiveRouteBackend activeRoutes;
  late ActiveRouteStore activeRoute;
  String? launchPayload;
  late Future<http.Response> Function() answer;

  Future<void> start({bool signedIn = true}) async {
    session = await testSession(signedIn: signedIn);
    settings = SettingsViewModel();
    await settings.load();
    activeRoute = activeRoutes.store(session);
    addTearDown(activeRoute.dispose);
    push = PushNotificationsService(
      activeRoute: activeRoute,
      launchPayload: () async => launchPayload,
      messaging: messaging,
      session: session,
      settings: settings,
      devices: DevicesApiService(
        session: session,
        client: MockClient((request) {
          final auth = request.headers['Authorization'];
          expect(auth, 'Bearer ${fakeJwt(session.userId!)}');
          if (request.method == 'PUT') {
            expect(jsonDecode(request.body), {'platform': 'ANDROID'});
          }
          calls.add(
            '${request.method} ${Uri.decodeFull(request.url.path)} '
            '${session.userId}',
          );
          return answer();
        }),
      ),
      showNotice: (notice) async => shown.add(notice),
      signOutTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(push.dispose);
    await push.init();
  }

  Future<void> signIn(String userId) async {
    await session.signIn(accessToken: fakeJwt(userId), refreshToken: 'ref');
    await pumpEventQueue();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    messaging = _FakeMessaging();
    calls = [];
    shown = [];
    activeRoutes = FakeActiveRouteBackend();
    launchPayload = null;
    answer = () async => http.Response('', 204);
  });

  test('en obrir l’app amb sessió, registra el dispositiu sense demanar '
      'permís', () async {
    await start();
    expect(calls, ['PUT /me/devices/tok:1 u1']);
    expect(messaging.permissionRequests, 0);
  });

  test('sense sessió no registra res fins que se n’inicia una', () async {
    await start(signedIn: false);
    expect(calls, isEmpty);

    await signIn('u2');
    expect(calls, ['PUT /me/devices/tok:1 u2']);
    expect(messaging.permissionRequests, 1);
  });

  test('en tancar la sessió, esborra el dispositiu abans de perdre els '
      'tokens', () async {
    await start();
    await session.signOut();
    await pumpEventQueue();

    expect(calls.last, 'DELETE /me/devices/tok:1 u1');
    expect(messaging.deletedTokens, 0);

    await signIn('u2');
    expect(calls.last, 'PUT /me/devices/tok:1 u2');
  });

  test('si el backend no el pot esborrar, invalida el token', () async {
    await start();
    answer = () async => http.Response('', 500);
    await session.signOut();
    await pumpEventQueue();

    expect(session.isSignedIn, isFalse);
    expect(messaging.deletedTokens, 1);
  });

  test('si el backend no respon, la sessió es tanca igualment', () async {
    await start();
    answer = () => Completer<http.Response>().future;
    await session.signOut();
    expect(session.isSignedIn, isFalse);
  });

  test('si va quedar registrat sense sessió, l’invalida en obrir', () async {
    SharedPreferences.setMockInitialValues({
      PushNotificationsService.registeredKey: true,
    });
    await start(signedIn: false);
    expect(messaging.deletedTokens, 1);
  });

  test('amb les notificacions desactivades no en rep', () async {
    await start();
    await settings.updateNotifications(notificationsEnabled: false);
    await pumpEventQueue();
    expect(calls.last, 'DELETE /me/devices/tok:1 u1');

    messaging.notices.add((
      title: 'Títol',
      body: 'Text',
      data: <String, dynamic>{},
    ));
    await pumpEventQueue();
    expect(shown, isEmpty);

    await settings.updateNotifications(notificationsEnabled: true);
    await pumpEventQueue();
    expect(calls.last, 'PUT /me/devices/tok:1 u1');
    expect(messaging.permissionRequests, 1);
  });

  test('si Firebase canvia el token, registra el nou', () async {
    await start();
    messaging.token = 'tok2';
    messaging.refreshes.add(null);
    await pumpEventQueue();
    expect(calls.last, 'PUT /me/devices/tok2 u1');
  });

  test('un error en registrar no es repeteix sol, però no bloqueja', () async {
    answer = () async => http.Response('', 500);
    await start();
    answer = () async => http.Response('', 204);
    messaging.refreshes.add(null);
    await pumpEventQueue();
    expect(calls, hasLength(2));
  });

  test('amb l’app oberta, mostra la notificació', () async {
    await start();
    messaging.notices.add((
      title: 'Títol',
      body: 'Text',
      data: <String, dynamic>{},
    ));
    await pumpEventQueue();
    expect(shown.single.title, 'Títol');
    expect(activeRoutes.calls, isEmpty);
  });

  group('ruta activa (#315)', () {
    const data = {'type': PushNotificationsService.activeRouteType};

    test('amb l’app oberta, la mostra i actualitza la ruta', () async {
      await start();
      await activeRoute.start(l3AndL5());
      activeRoutes.affectations = [affectationJson()];
      messaging.notices.add((title: 'Avís', body: 'L3', data: data));
      await pumpEventQueue();
      expect(shown, hasLength(1));
      expect(activeRoute.route?.affectations, hasLength(1));
      expect(activeRoute.openRequested.value, isFalse);
    });

    test('en tocar-la en segon pla, demana obrir el detall', () async {
      await start();
      await activeRoute.start(l3AndL5());
      messaging.opened.add({'type': 'CONTENT_REPORTED'});
      await pumpEventQueue();
      expect(activeRoute.openRequested.value, isFalse);

      messaging.opened.add(data);
      await pumpEventQueue();
      expect(activeRoute.openRequested.value, isTrue);
    });

    for (final fromSystem in [true, false]) {
      test('si obre l’app tancada (del sistema: $fromSystem)', () async {
        // La ruta es va iniciar abans de tancar l'app.
        final before = activeRoutes.store(await testSession());
        addTearDown(before.dispose);
        await before.start(l3AndL5());

        if (fromSystem) {
          messaging.initialData = data;
        } else {
          launchPayload = PushNotificationsService.activeRouteType;
        }
        await start();
        await pumpEventQueue();
        expect(activeRoute.openRequested.value, isTrue);
      });
    }

    test('si la ruta ja s’ha acabat, no obre res', () async {
      await start();
      messaging.opened.add(data);
      await pumpEventQueue();
      expect(activeRoute.openRequested.value, isFalse);
    });
  });

  test('a iOS no fa res', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await start();
    expect(calls, isEmpty);
  });
}
