import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/settings/services/preferences_api_service.dart';
import 'package:app_mobilicat/features/settings/services/recommendations_sync_service.dart';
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

  /// El valor de cada compte al backend.
  late Map<String, bool> accounts;
  late bool online;

  /// Obre l'app, amb el que hi hagi desat al dispositiu.
  Future<void> start({bool signedIn = true}) async {
    session = await testSession(signedIn: signedIn);
    settings = SettingsViewModel();
    final sync = RecommendationsSyncService(
      session: session,
      settings: settings,
      preferences: PreferencesApiService(
        session: session,
        client: MockClient((request) async {
          final userId = session.userId!;
          calls.add('${request.method} $userId');
          if (!online) return http.Response('', 503);
          if (request.method == 'PATCH') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            accounts[userId] = body['recommendationsEnabled'] as bool;
          }
          return http.Response(
            jsonEncode({'recommendationsEnabled': ?accounts[userId]}),
            200,
          );
        }),
      ),
    );
    addTearDown(sync.dispose);
    await sync.init();
    await pumpEventQueue();
  }

  Future<void> choose({required bool enabled}) async {
    await settings.updateRecommendations(recommendationsEnabled: enabled);
    await pumpEventQueue();
  }

  Future<void> signIn(String userId) async {
    await session.signIn(accessToken: fakeJwt(userId), refreshToken: 'ref');
    await pumpEventQueue();
  }

  bool enabled() => settings.settings.recommendationsEnabled;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    accounts = {'u1': true, 'u2': true};
    online = true;
  });

  test('en desactivar-les, ho envia al compte una vegada', () async {
    await start();
    expect(calls, ['GET u1']);

    await choose(enabled: false);
    await settings.updateDarkMode(isDarkMode: true);
    await pumpEventQueue();

    expect(calls, ['GET u1', 'PATCH u1']);
    expect(accounts['u1'], isFalse);
  });

  test('en un altre dispositiu, mana el compte', () async {
    accounts['u1'] = false;
    await start();

    expect(enabled(), isFalse);
    expect(calls, ['GET u1']);
  });

  test('les que ja eren desactivades al dispositiu passen al compte', () async {
    SharedPreferences.setMockInitialValues({'settings_recommendations': false});
    await start();

    expect(accounts['u1'], isFalse);
    expect(enabled(), isFalse);
  });

  test('un canvi sense connexió s’envia en tornar a obrir l’app', () async {
    await start();
    online = false;
    await choose(enabled: false);
    expect(accounts['u1'], isTrue);

    online = true;
    await start();
    expect(accounts['u1'], isFalse);
    expect(enabled(), isFalse);
  });

  test('el que tria un compte no passa a un altre', () async {
    await start();
    await choose(enabled: false);
    await session.signOut();
    await signIn('u2');

    expect(accounts, {'u1': false, 'u2': true});
    expect(enabled(), isTrue);

    await session.signOut();
    await signIn('u1');
    expect(accounts, {'u1': false, 'u2': true});
    expect(enabled(), isFalse);
  });

  test('sense sessió no envia res', () async {
    await start(signedIn: false);
    await choose(enabled: false);
    expect(calls, isEmpty);
  });

  test('si el backend no en diu res, es queda el del dispositiu', () async {
    accounts.clear();
    await start();
    expect(enabled(), isTrue);
  });
}
