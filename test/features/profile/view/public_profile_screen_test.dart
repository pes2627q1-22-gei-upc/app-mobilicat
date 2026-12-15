import 'dart:convert';

import 'package:app_mobilicat/features/profile/services/public_profile_api_service.dart';
import 'package:app_mobilicat/features/profile/view/public_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../services/public_profile_api_service_test.dart' show pau;

void main() {
  Future<void> pump(
    WidgetTester tester,
    Future<http.Response> Function(http.Request request) answer,
  ) async {
    final session = (await tester.runAsync(testSession))!;
    final api = PublicProfileApiService(
      session: session,
      client: MockClient(answer),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PublicProfileScreen(userId: 'u2', name: 'Pau', api: api),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('mostra el nom, el nivell, la bio i l’aniversari', (
    tester,
  ) async {
    await pump(
      tester,
      (request) async => request.url.path.endsWith('/avatar')
          ? http.Response('', 404)
          : http.Response.bytes(utf8.encode(jsonEncode(pau)), 200),
    );

    expect(find.text('@pau.bici'), findsOneWidget);
    expect(find.text('Col·laborador'), findsOneWidget);
    expect(find.text('12 punts'), findsOneWidget);
    expect(find.text('Sempre en bici'), findsOneWidget);
    expect(find.text('1 de maig de 2002'), findsOneWidget);
    // Res del compte ni cap opció
    expect(find.textContaining('Correu'), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('tocant el nivell mostra el seu progrés', (tester) async {
    await pump(
      tester,
      (request) async => request.url.path.endsWith('/avatar')
          ? http.Response('', 404)
          : http.Response.bytes(utf8.encode(jsonEncode(pau)), 200),
    );

    await tester.tap(find.byKey(const Key('public_profile_level')));
    await tester.pumpAndSettle();

    expect(find.text('Nivells de reputació'), findsOneWidget);
    expect(find.text('Referent'), findsOneWidget);
    expect(
      find.text('Li falten 38 punts per arribar a Fiable'),
      findsOneWidget,
    );
  });

  testWidgets('si falla, es pot tornar a provar', (tester) async {
    var fail = true;
    await pump(tester, (request) async {
      if (fail) return http.Response('', 500);
      return request.url.path.endsWith('/avatar')
          ? http.Response('', 404)
          : http.Response.bytes(utf8.encode(jsonEncode(pau)), 200);
    });
    expect(find.text('No s’ha pogut carregar el perfil.'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Torna-ho a provar'));
    await tester.pumpAndSettle();
    expect(find.text('@pau.bici'), findsOneWidget);
  });
}
