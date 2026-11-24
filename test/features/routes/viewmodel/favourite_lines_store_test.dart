import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/services/favourite_lines_local_storage.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_lines_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/session_fixture.dart';

const _l3 = FavouriteLine(
  agencyId: 'tmb',
  routeId: 'r3',
  name: 'L3',
  colorValue: 0xFF1EB53A,
);
const _l4 = FavouriteLine(
  agencyId: 'tmb',
  routeId: 'r4',
  name: 'L4',
  colorValue: 0xFFFFC600,
);

/// Emmagatzematge en memòria (una llista per compte) que es pot fer fallar o
/// aturar.
class _FakeStorage extends FavouriteLinesLocalStorage {
  _FakeStorage([List<FavouriteLine> initial = const []]) {
    byUser['u1'] = List.of(initial);
  }

  final Map<String, List<FavouriteLine>> byUser = {};
  bool failLoad = false;
  bool failSave = false;

  /// Escriptures que fallaran a continuació (després, ja van bé).
  int failNextSaves = 0;
  int loads = 0;
  int saves = 0;
  Completer<void>? loadGate;
  Completer<void>? saveGate;

  /// La llista del compte `u1`, el de la majoria de tests.
  List<FavouriteLine> get saved => byUser['u1'] ?? [];

  @override
  Future<List<FavouriteLine>> load(String userId) async {
    loads++;
    final gate = loadGate;
    final snapshot = List.of(byUser[userId] ?? <FavouriteLine>[]);
    await gate?.future;
    if (failLoad) throw StateError('no es pot llegir');
    return snapshot;
  }

  @override
  Future<void> save(String userId, List<FavouriteLine> lines) async {
    saves++;
    await saveGate?.future;
    if (failSave || failNextSaves-- > 0) {
      throw StateError('no es pot escriure');
    }
    byUser[userId] = List.of(lines);
  }
}

const _failure = 'No s’ha pogut desar el canvi. Torna-ho a provar.';
const _savedMessage = 'Línia desada en aquest dispositiu.';

void main() {
  late SessionService session;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    session = await testSession();
  });

  FavouriteLinesStore make(_FakeStorage storage) {
    final store = FavouriteLinesStore(storage: storage, session: session);
    addTearDown(store.dispose);
    return store;
  }

  test('desa i treu una línia', () async {
    final storage = _FakeStorage();
    final store = make(storage);

    expect(await store.toggle(_l3), _savedMessage);
    expect(store.isFavourite('tmb', 'r3'), isTrue);
    expect(store.lines, [_l3]);
    expect(storage.saved, [_l3]);

    expect(await store.toggle(_l3), 'Línia treta de les desades.');
    expect(store.isFavourite('tmb', 'r3'), isFalse);
    expect(store.lines, isEmpty);
    expect(storage.saved, isEmpty);
    expect(store.isPending('tmb', 'r3'), isFalse);
  });

  test('la llista exposada no es pot modificar', () async {
    final store = make(_FakeStorage([_l3]));
    await store.load();

    expect(() => store.lines.add(_l4), throwsUnsupportedError);
  });

  test('la mateixa ruta d’una altra agència és una altra línia', () async {
    final store = make(_FakeStorage([_l3]));
    await store.load();

    expect(store.isFavourite('tmb', 'r3'), isTrue);
    expect(store.isFavourite('fgc', 'r3'), isFalse);
  });

  test('persisteix en crear un altre store sobre el mateix disc', () async {
    const storage = FavouriteLinesLocalStorage();
    final first = FavouriteLinesStore(storage: storage, session: session);
    addTearDown(first.dispose);
    await first.toggle(_l3);

    final second = FavouriteLinesStore(storage: storage, session: session);
    addTearDown(second.dispose);
    expect(second.isFavourite('tmb', 'r3'), isFalse);
    await second.load();

    expect(second.isFavourite('tmb', 'r3'), isTrue);
    expect(second.lines.single.name, 'L3');
  });

  test('el canvi es veu d’immediat i el botó queda pendent', () async {
    final storage = _FakeStorage()..saveGate = Completer<void>();
    final store = make(storage);
    await store.load();

    final result = store.toggle(_l3);
    await pumpEventQueue();

    expect(store.isFavourite('tmb', 'r3'), isTrue);
    expect(store.isPending('tmb', 'r3'), isTrue);
    expect(await store.toggle(_l3), 'Un moment…');

    storage.saveGate!.complete();
    expect(await result, _savedMessage);
    expect(store.isPending('tmb', 'r3'), isFalse);
    expect(store.isFavourite('tmb', 'r3'), isTrue);
  });

  test('si l’escriptura falla en desar, es desfà', () async {
    final storage = _FakeStorage()..failSave = true;
    final store = make(storage);

    expect(await store.toggle(_l3), _failure);
    expect(store.isFavourite('tmb', 'r3'), isFalse);
    expect(store.lines, isEmpty);
    expect(storage.saved, isEmpty);
    expect(store.isPending('tmb', 'r3'), isFalse);
  });

  test('si l’escriptura falla en treure, la línia torna al seu lloc', () async {
    final storage = _FakeStorage([_l4, _l3]);
    final store = make(storage);
    await store.load();
    storage.failSave = true;

    expect(await store.toggle(_l3), _failure);
    expect(store.lines, [_l4, _l3]);
    expect(storage.saved, [_l4, _l3]);
  });

  test('un canvi que falla no desfà el d’una altra línia', () async {
    final storage = _FakeStorage()..saveGate = Completer<void>();
    final store = make(storage);
    await store.load();

    final first = store.toggle(_l3);
    final second = store.toggle(_l4);
    await pumpEventQueue();
    expect(store.lines.map((line) => line.name), ['L4', 'L3']);

    // La primera escriptura falla; la segona ja no.
    storage.failNextSaves = 1;
    storage.saveGate!.complete();

    expect(await first, _failure);
    expect(await second, _savedMessage);
    expect(store.lines, [_l4]);
    expect(storage.saved, [_l4]);
  });

  test('canvis ràpids de línies diferents no es perden', () async {
    final storage = _FakeStorage();
    final store = make(storage);

    final results = await Future.wait([store.toggle(_l3), store.toggle(_l4)]);

    expect(results, everyElement(_savedMessage));
    expect(store.lines.map((line) => line.name), unorderedEquals(['L3', 'L4']));
    expect(
      storage.saved.map((line) => line.name),
      unorderedEquals(['L3', 'L4']),
    );
  });

  test('les crides concurrents a load() fan una sola càrrega', () async {
    final storage = _FakeStorage([_l3])..loadGate = Completer<void>();
    final store = make(storage);

    final calls = [store.load(), store.load(), store.load()];
    storage.loadGate!.complete();
    await Future.wait(calls);
    await store.load();

    expect(storage.loads, 1);
    expect(store.isFavourite('tmb', 'r3'), isTrue);
  });

  test(
    'si la càrrega falla no s’escriu res i es pot tornar a provar',
    () async {
      final storage = _FakeStorage([_l3])..failLoad = true;
      final store = make(storage);

      expect(await store.toggle(_l4), _failure);
      expect(storage.saves, 0);
      expect(storage.saved, [_l3]);
      expect(store.lines, isEmpty);
      expect(store.isPending('tmb', 'r4'), isFalse);

      storage.failLoad = false;
      expect(await store.toggle(_l4), _savedMessage);
      expect(storage.saved, [_l4, _l3]);
    },
  );

  test('amb dades il·legibles al disc no se sobreescriuen', () async {
    SharedPreferences.setMockInitialValues({
      'routes.favourite_lines.v1.u1': '{no és json',
    });
    final store = FavouriteLinesStore(session: session);
    addTearDown(store.dispose);

    expect(await store.toggle(_l3), _failure);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('routes.favourite_lines.v1.u1'), '{no és json');
  });

  test('sense sessió demana iniciar-la i no canvia res', () async {
    final storage = _FakeStorage([_l3]);
    final signedOut = await testSession(signedIn: false);
    final store = FavouriteLinesStore(storage: storage, session: signedOut);
    addTearDown(store.dispose);
    await store.load();

    expect(await store.toggle(_l4), 'Inicia sessió per desar línies.');
    expect(store.isFavourite('tmb', 'r3'), isFalse);
    expect(store.lines, isEmpty);
    expect(storage.saves, 0);
    expect(storage.saved, [_l3]);
  });

  test('en tancar sessió s’amaguen però no s’esborren', () async {
    final storage = _FakeStorage([_l3]);
    final store = make(storage);
    await store.load();
    var notified = 0;
    store.addListener(() => notified++);

    await session.signOut();
    expect(notified, greaterThan(0));
    expect(store.isFavourite('tmb', 'r3'), isFalse);
    expect(store.lines, isEmpty);
    expect(storage.saved, [_l3]);

    await session.signIn(accessToken: fakeJwt('u1'), refreshToken: 'b');
    await pumpEventQueue();
    expect(store.isFavourite('tmb', 'r3'), isTrue);
  });

  group('comptes', () {
    Future<void> switchTo(String userId) async {
      await session.signOut();
      await session.signIn(accessToken: fakeJwt(userId), refreshToken: 'r');
    }

    test('dos comptes no es veuen les línies l’un de l’altre', () async {
      final storage = _FakeStorage();
      final store = make(storage);
      await store.toggle(_l3);
      expect(store.isFavourite('tmb', 'r3'), isTrue);

      await switchTo('u2');
      expect(store.isFavourite('tmb', 'r3'), isFalse);
      expect(store.lines, isEmpty);
      await pumpEventQueue();
      expect(store.lines, isEmpty);

      await store.toggle(_l4);
      expect(store.lines, [_l4]);
      expect(storage.byUser['u2'], [_l4]);
      expect(storage.byUser['u1'], [_l3]);
    });

    test('en tornar al primer compte recupera les seves línies', () async {
      final storage = _FakeStorage();
      final store = make(storage);
      await store.toggle(_l3);
      await switchTo('u2');
      await store.toggle(_l4);

      await switchTo('u1');
      await pumpEventQueue();

      expect(store.lines, [_l3]);
      expect(store.isFavourite('tmb', 'r4'), isFalse);
    });

    test('una càrrega tardana del compte anterior no es veu al nou', () async {
      final storage = _FakeStorage([_l3])..loadGate = Completer<void>();
      final store = make(storage);
      final lateLoad = store.load();

      storage.byUser['u2'] = [_l4];
      await switchTo('u2');
      storage.loadGate!.complete();
      await lateLoad;
      await pumpEventQueue();

      expect(store.lines, [_l4]);
      expect(store.isFavourite('tmb', 'r3'), isFalse);
    });

    test('una escriptura començada per a A va a la llista d’A', () async {
      final storage = _FakeStorage();
      final store = make(storage);
      await store.load();
      storage.saveGate = Completer<void>();

      final result = store.toggle(_l3);
      await pumpEventQueue();
      await switchTo('u2');
      await pumpEventQueue();
      expect(store.lines, isEmpty);

      storage.saveGate!.complete();
      expect(await result, _savedMessage);

      expect(storage.byUser['u1'], [_l3]);
      expect(storage.byUser['u2'] ?? [], isEmpty);
      expect(store.lines, isEmpty);
      expect(store.isPending('tmb', 'r3'), isFalse);
    });

    test('una escriptura d’A que falla no toca el que veu B', () async {
      final storage = _FakeStorage([_l3]);
      final store = make(storage);
      await store.load();
      storage
        ..saveGate = Completer<void>()
        ..failSave = true;

      final result = store.toggle(_l3);
      await pumpEventQueue();
      storage.byUser['u2'] = [_l3];
      await switchTo('u2');
      await pumpEventQueue();
      expect(store.lines, [_l3]);

      storage.saveGate!.complete();
      expect(await result, _failure);
      expect(store.lines, [_l3]);
    });

    test('amb sessió però sense userId no es llegeix ni s’escriu', () async {
      final storage = _FakeStorage([_l3]);
      final broken = await testSession(signedIn: false);
      await broken.signIn(accessToken: 'no-es-un-jwt', refreshToken: 'r');
      final store = FavouriteLinesStore(storage: storage, session: broken);
      addTearDown(store.dispose);

      expect(broken.isSignedIn, isTrue);
      expect(await store.toggle(_l4), _failure);
      await store.load();
      expect(store.lines, isEmpty);
      expect(storage.loads, 0);
      expect(storage.saves, 0);
    });

    test('el mateix compte continua després de renovar el token', () async {
      final storage = _FakeStorage([_l3]);
      final store = make(storage);
      await store.load();

      // Un token nou del mateix usuari: no es canvia de compte.
      await session.signIn(accessToken: fakeJwt('u1'), refreshToken: 'r2');

      expect(store.isFavourite('tmb', 'r3'), isTrue);
      expect(await store.toggle(_l4), _savedMessage);
      expect(storage.byUser['u1']!.length, 2);
    });
  });

  group('loadFailed', () {
    test('una lectura que falla es distingeix de no tenir línies', () async {
      final storage = _FakeStorage()..failLoad = true;
      final store = make(storage);

      await store.load();

      expect(store.loadFailed, isTrue);
      expect(store.lines, isEmpty);
    });

    test('es pot tornar a provar i ho esborra', () async {
      final storage = _FakeStorage([_l3])..failLoad = true;
      final store = make(storage);
      await store.load();

      storage.failLoad = false;
      await store.load();

      expect(store.loadFailed, isFalse);
      expect(store.lines, [_l3]);
    });

    test('sense sessió no hi ha error', () async {
      final storage = _FakeStorage()..failLoad = true;
      final store = make(storage);
      await store.load();

      await session.signOut();

      expect(store.loadFailed, isFalse);
    });
  });
}
