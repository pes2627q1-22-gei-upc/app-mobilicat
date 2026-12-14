import 'package:app_mobilicat/features/active_route/services/active_route_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/active_route_fixture.dart';

void main() {
  late SessionService session;
  late List<String> calls;
  late http.Response Function() reply;
  late DateTime now;
  late ActiveRouteApiService api;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    session = await testSession();
    calls = [];
    reply = () => http.Response('', 500);
    now = DateTime.now();
    api = ActiveRouteApiService(
      session: session,
      clock: () => now,
      client: MockClient((request) async {
        calls.add(request.method);
        return reply();
      }),
    );
  });

  Future<String> messageOf(Future<void> Function() call) async {
    try {
      await call();
    } on ActiveRouteException catch (e) {
      return e.message;
    }
    fail('Havia de fallar');
  }

  const cannotPut =
      '{"message":"Cannot PUT /me/active-route","error":"Not Found",'
      ' "statusCode":404}';
  const cannotDelete =
      '{"message":"Cannot DELETE /me/active-route","error":"Not Found",'
      ' "statusCode":404}';
  const noRoute =
      '{"message":"No active route","error":"Not Found","statusCode":404}';
  const generic = 'El servidor no respon ara mateix.';

  test('un 404 "Cannot PUT" vol dir que encara no està desplegat', () async {
    reply = () => http.Response(cannotPut, 404);
    expect(
      await messageOf(() => api.start(l3AndL5())),
      'Seguir el trajecte encara no està disponible.',
    );
  });

  test('un 404 "Cannot DELETE" també', () async {
    reply = () => http.Response(cannotDelete, 404);
    expect(
      await messageOf(api.finish),
      'Seguir el trajecte encara no està disponible.',
    );
  });

  test("un altre 404 en iniciar o finalitzar és l'error genèric", () async {
    reply = () => http.Response(noRoute, 404);
    expect(await messageOf(() => api.start(l3AndL5())), generic);
    expect(await messageOf(api.finish), generic);
    reply = () => http.Response('', 404);
    expect(await messageOf(() => api.start(l3AndL5())), generic);
  });

  test(
    'un 404 en consultar és que no hi ha cap ruta, també el "Cannot GET"',
    () async {
      reply = () => http.Response(noRoute, 404);
      expect(await api.fetch(), isNull);
      reply = () => http.Response(
        '{"message":"Cannot GET /me/active-route","statusCode":404}',
        404,
      );
      expect(await api.fetch(), isNull);
    },
  );

  test("un 400 és que les dades de l'itinerari no són vàlides", () async {
    reply = () => http.Response(
      '{"message":["endsAt must be valid"],"statusCode":400}',
      400,
    );
    expect(
      await messageOf(() => api.start(l3AndL5())),
      'No s’ha pogut iniciar el trajecte: '
      'les dades de l’itinerari no són vàlides.',
    );
  });

  test('un 401 és que la sessió ha caducat', () async {
    // Sense sessió, no hi ha token per renovar i el 401 arriba tal qual.
    final signedOut = ActiveRouteApiService(
      session: await testSession(signedIn: false),
      client: MockClient((_) async => http.Response('', 401)),
    );
    expect(
      await messageOf(() => signedOut.start(l3AndL5())),
      'La sessió ha caducat. Torna a iniciar sessió.',
    );
    expect(
      await messageOf(signedOut.finish),
      'La sessió ha caducat. Torna a iniciar sessió.',
    );
  });

  test("un altre estat és l'error genèric", () async {
    reply = () => http.Response('', 500);
    expect(await messageOf(() => api.start(l3AndL5())), generic);
    expect(await messageOf(api.finish), generic);
    expect(await messageOf(api.fetch), generic);
  });

  test('sense connexió ho diu', () async {
    final offline = ActiveRouteApiService(
      session: session,
      client: MockClient((_) async => throw http.ClientException('fora')),
    );
    expect(
      await messageOf(() => offline.start(l3AndL5())),
      'No s’ha pogut connectar amb el servidor.',
    );
  });

  test("no envia un itinerari que arriba d'aquí a més de 24 hores", () async {
    final itinerary = l3AndL5(inMinutes: 24 * 60);
    now = itinerary.endTime.subtract(const Duration(hours: 24, minutes: 1));
    expect(
      await messageOf(() => api.start(itinerary)),
      'Només es poden seguir trajectes que arribin en les pròximes 24 hores.',
    );
    expect(calls, isEmpty);
  });

  test('no envia un itinerari que ja ha acabat', () async {
    final itinerary = l3AndL5();
    now = itinerary.endTime;
    expect(
      await messageOf(() => api.start(itinerary)),
      'Aquest itinerari ja ha acabat.',
    );
    expect(calls, isEmpty);
  });

  test('envia el que arriba just dins de les 24 hores', () async {
    final itinerary = l3AndL5();
    now = itinerary.endTime.subtract(const Duration(hours: 24));
    reply = () => http.Response('', 500);
    await messageOf(() => api.start(itinerary));
    expect(calls, ['PUT']);
  });
}
