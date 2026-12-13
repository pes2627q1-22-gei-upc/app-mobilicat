import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/settings/services/language_sync_service.dart';
import 'package:app_mobilicat/features/settings/services/preferences_api_service.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SessionService session;
  late SettingsViewModel settings;
  late List<String> calls;
  late Future<http.Response> Function() answer;

  /// Com a l'app: les preferències encara s'estan llegint en començar.
  Future<void> start({bool signedIn = true}) async {
    session = await testSession(signedIn: signedIn);
    settings = SettingsViewModel();
    final sync = LanguageSyncService(
      session: session,
      settings: settings,
      preferences: PreferencesApiService(
        session: session,
        client: MockClient((request) {
          final auth = request.headers['Authorization'];
          expect(auth, 'Bearer ${fakeJwt(session.userId!)}');
          calls.add(
            '${request.method} ${request.url.path} ${request.body} '
            '${session.userId}',
          );
          return answer();
        }),
      ),
    );
    addTearDown(sync.dispose);
    await sync.init();
    await pumpEventQueue();
  }

  String patch(String code, [String userId = 'u1']) =>
      'PATCH /me/preferences ${jsonEncode({'language': code})} $userId';

  Future<void> signIn(String userId) async {
    await session.signIn(accessToken: fakeJwt(userId), refreshToken: 'ref');
    await pumpEventQueue();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'settings_language': 'es'});
    addTearDown(() => AppLanguage.setForTesting('ca'));
    calls = [];
    answer = () async => http.Response('{}', 200);
  });

  test('en obrir l’app amb sessió, envia l’idioma desat una vegada', () async {
    await start();
    expect(calls, [patch('es')]);
  });

  test('en canviar l’idioma, envia el nou', () async {
    await start();
    await settings.updateLanguage('en');
    await pumpEventQueue();
    expect(calls, [patch('es'), patch('en')]);
  });

  test('un altre canvi de preferències no el torna a enviar', () async {
    await start();
    await settings.updateDarkMode(isDarkMode: true);
    await pumpEventQueue();
    expect(calls, hasLength(1));
  });

  test('sense sessió no envia res fins que se n’inicia una', () async {
    await start(signedIn: false);
    await settings.updateLanguage('en');
    await pumpEventQueue();
    expect(calls, isEmpty);

    await signIn('u2');
    expect(calls, [patch('en', 'u2')]);
  });

  test('en entrar amb un altre compte, també l’hi envia', () async {
    await start();
    await session.signOut();
    await signIn('u2');
    expect(calls, [patch('es'), patch('es', 'u2')]);
  });

  test('amb canvis seguits, l’últim idioma arriba al final', () async {
    await start();
    final slow = Completer<http.Response>();
    answer = () => slow.future;
    await settings.updateLanguage('en');
    await pumpEventQueue();
    await settings.updateLanguage('ca');
    await pumpEventQueue();
    // El segon espera que el primer acabi.
    expect(calls, [patch('es'), patch('en')]);

    answer = () async => http.Response('{}', 200);
    slow.complete(http.Response('{}', 200));
    await pumpEventQueue();
    expect(calls, [patch('es'), patch('en'), patch('ca')]);
  });

  test('si falla, es torna a provar en el pròxim canvi', () async {
    answer = () async => http.Response('', 500);
    await start();
    expect(calls, [patch('es')]);

    answer = () async => http.Response('{}', 200);
    await settings.updateDarkMode(isDarkMode: true);
    await pumpEventQueue();
    expect(calls, [patch('es'), patch('es')]);
  });
}
