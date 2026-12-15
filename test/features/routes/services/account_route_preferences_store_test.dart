import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/account_route_preferences_store.dart';
import 'package:app_mobilicat/features/routes/services/route_preferences_store.dart';
import 'package:app_mobilicat/features/settings/services/preferences_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/session_fixture.dart';

const _device = LocalRoutePreferencesStore();

const _onlyBus = RoutePreferences(allowedModes: {LegMode.bus});
const _lessWalking = RoutePreferences(priority: RoutePriority.lessWalking);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SessionService session;
  late AccountRoutePreferencesStore store;

  /// El que hi ha desat a cada compte; sense valor, les d'un compte nou al
  /// backend (tot per defecte, sense bici compartida).
  late Map<String, RoutePreferences> accounts;

  /// Peticions rebudes: mètode i compte.
  late List<String> calls;
  late List<RoutePreferences> changes;

  /// Si té valor, respon això en lloc del que hi ha als comptes.
  Future<http.Response> Function(http.Request request)? answer;

  Future<http.Response> backend(http.Request request) async {
    expect(request.url.path, '/me/preferences');
    final userId = session.userId!;
    expect(request.headers['Authorization'], 'Bearer ${fakeJwt(userId)}');
    calls.add('${request.method} $userId');
    if (answer case final answer?) return await answer(request);
    if (request.method == 'PATCH') {
      accounts[userId] = RoutePreferences.fromAccountJson(
        jsonDecode(request.body),
      )!;
    }
    final saved =
        accounts[userId] ?? AccountRoutePreferencesStore.backendDefaults;
    return http.Response(
      jsonEncode({'language': 'ca', ...saved.toAccountJson()}),
      200,
    );
  }

  Future<http.Response> offline(http.Request _) async =>
      throw http.ClientException('sense connexió');

  /// Obre l'app: un magatzem nou amb el que hi ha al dispositiu.
  Future<void> open({bool signedIn = true, String userId = 'u1'}) async {
    session = await testSession(signedIn: signedIn, userId: userId);
    store = AccountRoutePreferencesStore(
      session: session,
      api: PreferencesApiService(session: session, client: MockClient(backend)),
    );
    addTearDown(store.dispose);
    store.changes.listen(changes.add);
    await store.init();
    await pumpEventQueue();
  }

  Future<void> signIn(String userId) async {
    await session.signIn(accessToken: fakeJwt(userId), refreshToken: 'ref');
    await pumpEventQueue();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    accounts = {};
    calls = [];
    changes = [];
    answer = null;
  });

  group('sense sessió', () {
    test('només es desen al dispositiu', () async {
      await open(signedIn: false);
      await store.save(_onlyBus);

      expect(await store.load(), _onlyBus);
      expect(await _device.load(), _onlyBus);
      expect(calls, isEmpty);
    });

    test('en entrar, passen al compte si té les per defecte', () async {
      await open(signedIn: false);
      await store.save(_onlyBus);
      await signIn('u1');

      expect(accounts, {'u1': _onlyBus});
      expect(await store.load(), _onlyBus);
      expect(changes, isEmpty);
    });

    test('en entrar, manen les del compte si en té', () async {
      await open(signedIn: false);
      await store.save(_onlyBus);
      accounts['u1'] = _lessWalking;
      await signIn('u1');

      expect(accounts, {'u1': _lessWalking});
      expect(await store.load(), _lessWalking);
      expect(changes, [_lessWalking]);
    });
  });

  group('amb sessió', () {
    test('en obrir l’app, baixa les del compte', () async {
      accounts['u1'] = _lessWalking;
      await open();

      expect(calls, ['GET u1']);
      expect(await store.load(), _lessWalking);
      expect(changes, [_lessWalking]);
    });

    test('si són les mateixes, no avisa de cap canvi', () async {
      accounts['u1'] = _lessWalking;
      await open();
      await open();

      expect(calls, ['GET u1', 'GET u1']);
      expect(changes, hasLength(1));
    });

    test('les que ja hi havia al dispositiu passen al compte', () async {
      await _device.save(_onlyBus);
      await open();

      expect(calls, ['GET u1', 'PATCH u1']);
      expect(accounts, {'u1': _onlyBus});
    });

    test('en canviar-les, s’envien al compte', () async {
      await open();
      await store.save(_onlyBus);

      // El primer PATCH és el defecte de la bici compartida en un compte nou.
      expect(calls, ['GET u1', 'PATCH u1', 'PATCH u1']);
      expect(accounts, {'u1': _onlyBus});
      expect(await _device.load(), _onlyBus);
      expect(changes, isEmpty);
    });

    test('restablertes en un altre dispositiu, aquí també', () async {
      await open();
      await store.save(_onlyBus);
      accounts['u1'] = RoutePreferences.defaults;
      await open();

      expect(await store.load(), RoutePreferences.defaults);
      expect(accounts['u1'], RoutePreferences.defaults);
    });

    test('un altre compte no rep les de l’anterior', () async {
      await open();
      await store.save(_onlyBus);
      await session.signOut();
      await signIn('u2');

      // El compte nou rep el defecte de l'app (bici compartida activada).
      expect(accounts, {'u1': _onlyBus, 'u2': RoutePreferences.defaults});
      expect(await store.load(), RoutePreferences.defaults);
      expect(changes, [RoutePreferences.defaults]);
    });
  });

  group('bici compartida per defecte', () {
    const noBikes = RoutePreferences(useBikeShare: false);
    const ownerJson = '{"userId":"u1","pending":false}';

    Future<bool?> decided(String userId) async =>
        (await SharedPreferences.getInstance()).getBool(
          '${AccountRoutePreferencesStore.bikeShareDefaultKey}$userId',
        );

    test('un compte sense tocar rep el defecte de l’app, una vegada', () async {
      await open();

      expect(calls, ['GET u1', 'PATCH u1']);
      expect(accounts['u1'], RoutePreferences.defaults);
      expect(accounts['u1']!.useBikeShare, isTrue);
      expect(await store.load(), RoutePreferences.defaults);
      expect(await decided('u1'), isTrue);
      expect(changes, isEmpty);
    });

    test('després, un «no» explícit es respecta', () async {
      await open();
      await store.save(noBikes);
      expect(accounts['u1'], noBikes);

      calls.clear();
      await open();

      expect(calls, ['GET u1']);
      expect(accounts['u1'], noBikes);
      expect(await store.load(), noBikes);
    });

    test('un «no» desat abans de la migració guanya', () async {
      answer = offline;
      await open();
      expect(await decided('u1'), isNull);

      // L'usuari ho desactiva sense connexió.
      await store.save(noBikes);
      expect(await decided('u1'), isTrue);

      answer = null;
      calls.clear();
      await open();

      expect(calls, ['PATCH u1']);
      expect(accounts['u1'], noBikes);
      expect(await store.load(), noBikes);
    });

    test('la còpia del dispositiu ja sincronitzada també migra', () async {
      // Abans del canvi: sincronitzada amb el compte, sense bici compartida.
      SharedPreferences.setMockInitialValues({
        LocalRoutePreferencesStore.storageKey: jsonEncode(noBikes.toJson()),
        AccountRoutePreferencesStore.ownerKey: ownerJson,
      });
      accounts['u1'] = noBikes;
      await open();

      expect(accounts['u1'], RoutePreferences.defaults);
      expect(await store.load(), RoutePreferences.defaults);
      expect(changes, [RoutePreferences.defaults]);

      // I només una vegada: un «no» posterior no es toca.
      await store.save(noBikes);
      calls.clear();
      await open();
      expect(calls, ['GET u1']);
      expect(accounts['u1'], noBikes);
    });

    test('un compte amb altres preferències no es toca', () async {
      accounts['u1'] = const RoutePreferences(
        allowedModes: {LegMode.bus},
        useBikeShare: false,
      );
      await open();

      expect(calls, ['GET u1']);
      expect(accounts['u1']!.useBikeShare, isFalse);
      expect(changes, [accounts['u1']]);
      // Ja no es tornarà a mirar.
      expect(await decided('u1'), isTrue);
    });

    test('un «no» triat sense sessió passa al compte tal com és', () async {
      await open(signedIn: false);
      await store.save(noBikes);
      await signIn('u1');

      expect(accounts['u1'], noBikes);
      expect(await store.load(), noBikes);
      expect(changes, isEmpty);

      calls.clear();
      await open();
      expect(calls, ['GET u1']);
      expect(accounts['u1'], noBikes);
    });

    test('la còpia sense sessió amb «no» es queda tal com és', () async {
      await _device.save(noBikes);
      await open(signedIn: false);

      expect(await store.load(), noBikes);
      expect(calls, isEmpty);
    });

    test('cada compte migra pel seu compte', () async {
      await open();
      await store.save(noBikes);
      await session.signOut();
      await signIn('u2');

      expect(accounts['u1'], noBikes);
      expect(accounts['u2'], RoutePreferences.defaults);
      expect(await decided('u2'), isTrue);
    });
  });

  group('si el backend no respon', () {
    test('queden al dispositiu i s’envien en tornar a obrir l’app', () async {
      await open();
      answer = offline;
      await store.save(_onlyBus);
      expect(await store.load(), _onlyBus);
      // Al compte només hi ha el defecte de la bici compartida.
      expect(accounts, {'u1': RoutePreferences.defaults});

      answer = null;
      accounts['u1'] = _lessWalking;
      calls.clear();
      await open();

      // El canvi pendent no es perd, encara que el compte en tingui d'altres.
      expect(calls, ['PATCH u1']);
      expect(accounts, {'u1': _onlyBus});
    });

    test('o en el pròxim canvi', () async {
      await open();
      answer = offline;
      await store.save(_onlyBus);
      answer = null;
      await store.save(_lessWalking);

      expect(accounts, {'u1': _lessWalking});
    });

    test('en obrir l’app, es queden les del dispositiu', () async {
      await _device.save(_onlyBus);
      answer = offline;
      await open();

      expect(await store.load(), _onlyBus);
      expect(changes, isEmpty);
    });

    test('un backend que encara no les desa no les canvia', () async {
      await _device.save(_onlyBus);
      answer = (_) async => http.Response('{"language":"ca"}', 200);
      await open();

      expect(calls, ['GET u1']);
      expect(await store.load(), _onlyBus);
      expect(changes, isEmpty);
    });
  });

  group('mentre s’espera el backend', () {
    test('un canvi de l’usuari mana sobre les que arriben', () async {
      final slow = Completer<http.Response>();
      answer = (_) => slow.future;
      final opened = open();
      await pumpEventQueue();

      final saved = store.save(_onlyBus);
      answer = null;
      slow.complete(
        http.Response(jsonEncode(_lessWalking.toAccountJson()), 200),
      );
      await Future.wait([opened, saved]);

      expect(changes, isEmpty);
      expect(await store.load(), _onlyBus);
      expect(accounts, {'u1': _onlyBus});
    });

    test('amb canvis seguits, l’últim queda al compte', () async {
      await open();
      await Future.wait([store.save(_lessWalking), store.save(_onlyBus)]);

      expect(accounts, {'u1': _onlyBus});
      expect(await store.load(), _onlyBus);
    });

    test('la resposta d’un altre compte es descarta', () async {
      final slow = Completer<http.Response>();
      answer = (_) => slow.future;
      final opened = open();
      await pumpEventQueue();

      await session.signOut();
      accounts['u2'] = _onlyBus;
      answer = null;
      await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'ref');
      slow.complete(
        http.Response(jsonEncode(_lessWalking.toAccountJson()), 200),
      );
      await opened;
      await pumpEventQueue();

      expect(changes, [_onlyBus]);
      expect(await store.load(), _onlyBus);
    });
  });
}
