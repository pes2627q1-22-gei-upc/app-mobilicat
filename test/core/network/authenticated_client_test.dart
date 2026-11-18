import 'dart:convert';

import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Proveïdor de tokens simulat: compta les renovacions.
class _FakeTokens implements AuthTokenProvider {
  _FakeTokens({this.token = 'old', this.renewed = 'new'});

  String? token;

  /// Token que retorna la renovació (null = sessió caducada).
  final String? renewed;
  int refreshCalls = 0;

  @override
  Future<String?> get accessToken async => token;

  @override
  Future<String?> refreshAccessToken() async {
    refreshCalls++;
    token = renewed;
    return renewed;
  }
}

void main() {
  test('afegeix la capçalera Authorization', () async {
    late http.Request sent;
    final client = AuthenticatedClient(
      _FakeTokens(),
      inner: MockClient((request) async {
        sent = request;
        return http.Response('ok', 200);
      }),
    );

    final response = await client.get(Uri.parse('https://api.test/auth/me'));

    expect(response.statusCode, 200);
    expect(sent.headers['Authorization'], 'Bearer old');
  });

  test('sense sessió no envia cap token', () async {
    late http.Request sent;
    final client = AuthenticatedClient(
      _FakeTokens(token: null),
      inner: MockClient((request) async {
        sent = request;
        return http.Response('ok', 200);
      }),
    );

    await client.get(Uri.parse('https://api.test/x'));

    expect(sent.headers.containsKey('Authorization'), isFalse);
  });

  test('amb un 401 renova el token i repeteix la petició una vegada', () async {
    final tokens = _FakeTokens();
    final sentTokens = <String?>[];
    final sentBodies = <String>[];
    final client = AuthenticatedClient(
      tokens,
      inner: MockClient((request) async {
        sentTokens.add(request.headers['Authorization']);
        sentBodies.add(request.body);
        return request.headers['Authorization'] == 'Bearer new'
            ? http.Response('{"ok":true}', 200)
            : http.Response('', 401);
      }),
    );

    final response = await client.post(
      Uri.parse('https://api.test/favourites'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'stopId': 's1'}),
    );

    expect(response.statusCode, 200);
    expect(tokens.refreshCalls, 1);
    expect(sentTokens, ['Bearer old', 'Bearer new']);
    // La petició repetida porta el mateix cos.
    expect(sentBodies, ['{"stopId":"s1"}', '{"stopId":"s1"}']);
  });

  test(
    'si torna a rebre un 401 després de renovar, no ho repeteix més',
    () async {
      final tokens = _FakeTokens();
      var calls = 0;
      final client = AuthenticatedClient(
        tokens,
        inner: MockClient((_) async {
          calls++;
          return http.Response('', 401);
        }),
      );

      final response = await client.get(Uri.parse('https://api.test/auth/me'));

      expect(response.statusCode, 401);
      expect(calls, 2);
      expect(tokens.refreshCalls, 1);
    },
  );

  test('si no es pot renovar, retorna el 401 original', () async {
    final tokens = _FakeTokens(renewed: null);
    var calls = 0;
    final client = AuthenticatedClient(
      tokens,
      inner: MockClient((_) async {
        calls++;
        return http.Response('{"message":"Unauthorized"}', 401);
      }),
    );

    final response = await client.get(Uri.parse('https://api.test/auth/me'));

    expect(response.statusCode, 401);
    expect(response.body, '{"message":"Unauthorized"}');
    expect(calls, 1);
  });

  test('els altres errors no fan renovar el token', () async {
    final tokens = _FakeTokens();
    final client = AuthenticatedClient(
      tokens,
      inner: MockClient((_) async => http.Response('', 500)),
    );

    final response = await client.get(Uri.parse('https://api.test/auth/me'));

    expect(response.statusCode, 500);
    expect(tokens.refreshCalls, 0);
  });
}
