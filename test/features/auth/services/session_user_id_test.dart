import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';

String _token(Object payload, {bool pad = false}) {
  var body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  if (!pad) body = body.replaceAll('=', '');
  return 'eyJhbGciOiJIUzI1NiJ9.$body.sig';
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<SessionService> signedInWith(String token) async {
    final session = SessionService(
      client: MockClient((_) async => http.Response('', 200)),
    );
    await session.signIn(accessToken: token, refreshToken: 'r');
    return session;
  }

  test('sense sessió no hi ha userId', () async {
    final session = await testSession(signedIn: false);
    expect(session.userId, isNull);
  });

  test('llegeix el sub del token, amb o sense padding', () async {
    expect((await signedInWith(_token({'sub': 'abc'}))).userId, 'abc');
    expect((await signedInWith(_token({'sub': 'ab'}, pad: true))).userId, 'ab');
    expect((await signedInWith(_token({'sub': 42}))).userId, '42');
  });

  test('llegeix sub amb caràcters que usen - i _ de base64url', () async {
    final session = await signedInWith(_token({'sub': '???>>>~~~'}));
    expect(session.userId, '???>>>~~~');
  });

  test('un token malformat dona null i no llança', () async {
    for (final token in [
      'no-es-un-jwt',
      'a.b',
      'a.b.c.d',
      'a.@@@.c',
      'a.${base64Url.encode(utf8.encode('no json'))}.c',
      _token(['no', 'és', 'un', 'mapa']),
      _token({'altre': 'x'}),
      _token({'sub': ''}),
      _token({'sub': null}),
      _token({
        'sub': {'a': 1},
      }),
    ]) {
      final session = await signedInWith(token);
      expect(session.userId, isNull, reason: token);
    }
  });

  test('segueix funcionant després de renovar el token', () async {
    final first = _token({'sub': 'u1'});
    final renewed = _token({'sub': 'u1', 'exp': 99});
    final session = SessionService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'accessToken': renewed, 'refreshToken': 'r2'}),
          200,
        ),
      ),
    );
    await session.signIn(accessToken: first, refreshToken: 'r1');
    expect(session.userId, 'u1');

    expect(await session.refreshAccessToken(), renewed);
    expect(session.userId, 'u1');
  });

  test('en tancar sessió deixa de haver-hi userId', () async {
    final session = await testSession();
    expect(session.userId, 'u1');

    await session.signOut();
    expect(session.userId, isNull);
  });
}
