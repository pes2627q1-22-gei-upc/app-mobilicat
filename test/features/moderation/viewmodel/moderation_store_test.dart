import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/session_fixture.dart';

const _report = ContentReport(
  targetType: ReportTargetType.incident,
  targetId: 'i1',
  reason: ReportReason.misinformation,
);

http.Response _json(Object body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  late SessionService session;
  late http.Response Function(http.Request) respond;

  Future<ModerationStore> makeStore({bool signedIn = true}) async {
    session = await testSession(signedIn: signedIn);
    final store = ModerationStore(
      service: ModerationApiService(
        client: MockClient((request) async => respond(request)),
        session: session,
      ),
      session: session,
    );
    addTearDown(store.dispose);
    // Deixa acabar la lectura del que hi ha desat.
    await Future<void>.delayed(Duration.zero);
    return store;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    respond = (_) => _json({}, 201);
  });

  group('denunciar', () {
    test('si va bé, el contingut s’amaga i es desa per al compte', () async {
      final store = await makeStore();
      await store.report(_report);

      expect(store.isHidden(ReportTargetType.incident, 'i1'), isTrue);
      expect(store.isHidden(ReportTargetType.chatMessage, 'i1'), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('moderation.hidden.v1.u1'), ['INCIDENT:i1']);
    });

    test('es pot tornar a mostrar', () async {
      final store = await makeStore();
      await store.report(_report);
      store.reveal(ReportTargetType.incident, 'i1');
      expect(store.isHidden(ReportTargetType.incident, 'i1'), isFalse);
    });

    test('el que ja estava desat surt amagat en obrir l’app', () async {
      SharedPreferences.setMockInitialValues({
        'moderation.hidden.v1.u1': ['CHAT_MESSAGE:m9'],
      });
      final store = await makeStore();
      expect(store.isHidden(ReportTargetType.chatMessage, 'm9'), isTrue);
    });

    test('si ja l’havia denunciat, també s’amaga i avisa', () async {
      respond = (_) => _json({}, 409);
      final store = await makeStore();
      await expectLater(
        store.report(_report),
        throwsA(
          isA<ModerationException>().having(
            (e) => e.kind,
            'kind',
            ModerationErrorKind.alreadyReported,
          ),
        ),
      );
      expect(store.isHidden(ReportTargetType.incident, 'i1'), isTrue);
    });

    test('si falla, no s’amaga', () async {
      respond = (_) => _json({'message': 'Cannot POST /reports'}, 404);
      final store = await makeStore();
      await expectLater(
        store.report(_report),
        throwsA(isA<ModerationException>()),
      );
      expect(store.isHidden(ReportTargetType.incident, 'i1'), isFalse);
    });

    test('un 403 account_blocked marca el compte com a bloquejat', () async {
      respond = (_) => _json({
        'errorCode': 'account_blocked',
        'restriction': {'reason': 'Spam'},
      }, 403);
      final store = await makeStore();
      await expectLater(
        store.report(_report),
        throwsA(isA<ModerationException>()),
      );
      expect(store.isBlocked, isTrue);
      expect(store.restriction?.reason, 'Spam');
    });
  });

  group('estat del compte', () {
    test('refresh llegeix el bloqueig i la sol·licitud', () async {
      respond = (_) => _json({
        'restriction': {'reason': 'Spam'},
        'blockAppeal': {'status': 'REJECTED', 'resolution': 'No'},
      }, 200);
      final store = await makeStore();
      await store.refresh();
      expect(store.isBlocked, isTrue);
      expect(store.blockAppeal?.status, AppealStatus.rejected);
    });

    test('si falla, es queda com estava', () async {
      respond = (_) => _json({}, 500);
      final store = await makeStore();
      store.markBlocked();
      await store.refresh();
      expect(store.isBlocked, isTrue);
    });

    test('un bloqueig amb data de fi s’acaba sol', () async {
      final store = await makeStore();
      final now = DateTime.now();
      store.markBlocked(
        AccountRestriction(blockedUntil: now.add(const Duration(hours: 1))),
      );
      expect(store.isBlocked, isTrue);
      store.markBlocked(
        AccountRestriction(
          blockedUntil: now.subtract(const Duration(seconds: 1)),
        ),
      );
      expect(store.isBlocked, isFalse);
    });

    test('en iniciar sessió es demana l’estat del compte', () async {
      respond = (_) => _json({
        'restriction': {'reason': 'Spam'},
        'blockAppeal': null,
      }, 200);
      final store = await makeStore(signedIn: false);

      await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'ref');
      await pumpEventQueue();

      expect(store.restriction?.reason, 'Spam');
    });

    test('sense sessió no demana res', () async {
      var calls = 0;
      respond = (_) {
        calls++;
        return _json({}, 200);
      };
      final store = await makeStore(signedIn: false);
      await store.refresh();
      expect(calls, 0);
    });

    test('en tancar la sessió s’oblida tot el del compte', () async {
      final store = await makeStore();
      await store.report(_report);
      store.markBlocked(const AccountRestriction(reason: 'x'));

      await session.signOut();

      expect(store.isBlocked, isFalse);
      expect(store.isHidden(ReportTargetType.incident, 'i1'), isFalse);
    });
  });

  group('recórrer el bloqueig', () {
    test('desa la sol·licitud enviada', () async {
      respond = (_) => _json({'appealId': 'a1', 'status': 'PENDING'}, 201);
      final store = await makeStore();
      await store.appealBlock('No he fet res de dolent');
      expect(store.blockAppeal?.appealId, 'a1');
    });

    test('409: es mostra com a pendent', () async {
      respond = (_) => _json({}, 409);
      final store = await makeStore();
      await expectLater(
        store.appealBlock('No he fet res de dolent'),
        throwsA(isA<ModerationException>()),
      );
      expect(store.blockAppeal?.status, AppealStatus.pending);
    });

    test('409 perquè ja no està bloquejat: es treu el bloqueig', () async {
      respond = (_) => _json({'message': 'Your account is not blocked'}, 409);
      final store = await makeStore();
      store.markBlocked();
      await expectLater(
        store.appealBlock('No he fet res de dolent'),
        throwsA(isA<ModerationException>()),
      );
      expect(store.isBlocked, isFalse);
    });
  });
}
