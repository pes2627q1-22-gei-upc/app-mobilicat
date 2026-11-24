import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/fake_stations_api.dart';
import '../fixtures/session_fixture.dart';

const _urquinaona = FavouriteStation(stationId: 's1', name: 'Urquinaona');
const _failure = 'No s’ha pogut desar el canvi. Torna-ho a provar.';

void main() {
  late SessionService session;

  setUp(() async {
    session = await testSession();
  });

  Future<(FavouriteStationsStore, FakeStationsApi)> make([
    List<FavouriteStation>? initial,
    SessionService? withSession,
  ]) async {
    final api = FakeStationsApi(withSession ?? session, initial);
    final store = FavouriteStationsStore(
      service: api,
      session: withSession ?? session,
    );
    addTearDown(store.dispose);
    return (store, api);
  }

  test(
    'desa la parada d’immediat i la substitueix per la del servidor',
    () async {
      final (store, api) = await make();
      await store.load();
      api.gate = Completer<void>();

      final result = store.toggle(stationId: 's1', name: 'Urquinaona');
      await pumpEventQueue();

      expect(store.isFavourite('s1'), isTrue);
      expect(store.isPending('s1'), isTrue);
      expect(store.stations.single.stationName, isNull);

      api.gate!.complete();
      expect(await result, 'Parada desada. La trobaràs a Rutes.');
      expect(store.isPending('s1'), isFalse);
      expect(store.stations.single.stationName, 'Del servidor');
    },
  );

  test('treu la parada d’immediat', () async {
    final (store, api) = await make([_urquinaona]);
    await store.load();
    api.gate = Completer<void>();

    final result = store.toggle(stationId: 's1', name: 'Urquinaona');
    await pumpEventQueue();
    expect(store.isFavourite('s1'), isFalse);

    api.gate!.complete();
    expect(await result, 'Parada treta de les desades.');
    expect(store.isFavourite('s1'), isFalse);
    expect(api.server, isEmpty);
  });

  test('si desar falla, es desfà amb el missatge del servei', () async {
    final (store, api) = await make();
    await store.load();
    api.error = const FavouriteStationsException('Sense connexió.');

    expect(await store.toggle(stationId: 's1', name: 'U'), 'Sense connexió.');
    expect(store.isFavourite('s1'), isFalse);
    expect(store.stations, isEmpty);
    expect(store.isPending('s1'), isFalse);
  });

  test('si treure falla, la parada torna al seu lloc', () async {
    const other = FavouriteStation(stationId: 's2', name: 'Sants');
    final (store, api) = await make([other, _urquinaona]);
    await store.load();
    api.error = const FavouriteStationsException('Sense connexió.');

    expect(await store.toggle(stationId: 's1', name: 'U'), 'Sense connexió.');
    expect(store.stations.map((station) => station.stationId), ['s2', 's1']);
  });

  test(
    'un error qualsevol també es desfà i no deixa el botó bloquejat',
    () async {
      final (store, api) = await make([_urquinaona]);
      await store.load();
      api.error = Exception('inesperat');

      expect(await store.toggle(stationId: 's1', name: 'U'), _failure);
      expect(store.isFavourite('s1'), isTrue);
      expect(store.isPending('s1'), isFalse);

      expect(await store.toggle(stationId: 's2', name: 'S'), _failure);
      expect(store.isFavourite('s2'), isFalse);
      expect(store.isPending('s2'), isFalse);
    },
  );

  test('un canvi que falla no desfà el d’una altra parada', () async {
    final (store, api) = await make();
    await store.load();
    api.gate = Completer<void>();

    final first = store.toggle(stationId: 's1', name: 'U');
    final second = store.toggle(stationId: 's2', name: 'S');
    await pumpEventQueue();
    api.error = const FavouriteStationsException('Error.');
    api.gate!.complete();
    await pumpEventQueue();

    expect(await first, 'Error.');
    expect(await second, 'Error.');
    expect(store.stations, isEmpty);
  });

  test('sense sessió demana iniciar-la i no canvia res', () async {
    final signedOut = await testSession(signedIn: false);
    final (store, api) = await make([_urquinaona], signedOut);

    expect(
      await store.toggle(stationId: 's2', name: 'S'),
      'Inicia sessió per desar parades.',
    );
    expect(store.stations, isEmpty);
    expect(api.server, [_urquinaona]);
  });

  test('persisteix: un store nou la troba marcada', () async {
    final (first, api) = await make();
    await first.toggle(stationId: 's1', name: 'Urquinaona');

    final second = FavouriteStationsStore(service: api, session: session);
    addTearDown(second.dispose);
    await second.load();

    expect(second.isFavourite('s1'), isTrue);
  });

  test(
    'tancar sessió mentre es desa no hi retorna les dades de l’usuari',
    () async {
      final (store, api) = await make();
      await store.load();
      api.gate = Completer<void>();

      final result = store.toggle(stationId: 's1', name: 'U');
      await pumpEventQueue();
      expect(store.isFavourite('s1'), isTrue);

      await session.signOut();
      await pumpEventQueue();
      expect(store.stations, isEmpty);

      api.gate!.complete();
      await result;
      expect(store.stations, isEmpty);
      expect(store.isPending('s1'), isFalse);
    },
  );

  test('tancar sessió mentre es desa i fallar tampoc hi retorna res', () async {
    final (store, api) = await make([_urquinaona]);
    await store.load();
    api.gate = Completer<void>();

    final result = store.toggle(stationId: 's1', name: 'U');
    await pumpEventQueue();
    await session.signOut();
    await pumpEventQueue();

    api.error = Exception('error');
    api.gate!.complete();
    expect(await result, _failure);
    expect(store.stations, isEmpty);
  });

  test(
    'si el compte canvia mentre es carrega, no s’envia cap petició',
    () async {
      final (store, api) = await make();
      api.gate = Completer<void>();

      final result = store.toggle(stationId: 's1', name: 'U');
      await pumpEventQueue();
      await session.signOut();
      await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'r');
      api.gate!.complete();

      expect(await result, contains('Torna-ho a provar'));
      expect(api.server, isEmpty);
      expect(api.creates, 0);
      expect(store.isPending('s1'), isFalse);
    },
  );

  test('load() sense sessió no notifica si no hi havia res', () async {
    final signedOut = await testSession(signedIn: false);
    final (store, _) = await make(null, signedOut);
    var notified = 0;
    store.addListener(() => notified++);

    await store.load();

    expect(notified, 0);
  });

  group('loadFailed', () {
    test('una càrrega que falla es distingeix de no tenir parades', () async {
      final (store, api) = await make();
      api.error = const FavouriteStationsException('Sense xarxa.');

      await store.load();

      expect(store.loadFailed, isTrue);
      expect(store.stations, isEmpty);
    });

    test('una càrrega correcta ho esborra', () async {
      final (store, api) = await make([_urquinaona]);
      api.error = const FavouriteStationsException('Sense xarxa.');
      await store.load();

      api.error = null;
      await store.load();

      expect(store.loadFailed, isFalse);
      expect(store.stations, [_urquinaona]);
    });

    test('canviar de sessió ho esborra', () async {
      final (store, api) = await make();
      api.error = const FavouriteStationsException('Sense xarxa.');
      await store.load();

      await session.signOut();

      expect(store.loadFailed, isFalse);
    });
  });
}
