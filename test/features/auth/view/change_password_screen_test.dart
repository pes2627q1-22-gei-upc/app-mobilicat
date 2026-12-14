import 'dart:convert';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/view/change_password_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Canvi de contrasenya des del perfil (US #46).
void main() {
  late List<http.Request> requests;
  late int statusCode;

  Future<void> pump(WidgetTester tester) async {
    requests = [];
    final service = AuthApiService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', statusCode);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ChangePasswordScreen(email: 'anna@example.com', service: service),
      ),
    );
  }

  testWidgets('envia l’enllaç al correu del compte i ho confirma', (
    tester,
  ) async {
    statusCode = 204;
    await pump(tester);
    expect(find.text('anna@example.com'), findsOneWidget);
    expect(requests, isEmpty);

    await tester.tap(find.text('Envia l’enllaç'));
    await tester.pumpAndSettle();

    expect(requests.single.url.path, '/auth/password/forgot');
    expect(jsonDecode(requests.single.body), {
      'email': 'anna@example.com',
      'language': AppLanguage.code,
    });
    expect(find.text('Mira el teu correu'), findsOneWidget);

    await tester.tap(find.text('Torna a enviar l’enllaç'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
  });

  for (final (code, message) in [
    (429, 'Ja has demanat un enllaç fa poc. Espera uns minuts.'),
    (503, 'No s’ha pogut enviar el correu.'),
  ]) {
    testWidgets('si respon $code, ho diu i es pot tornar a provar', (
      tester,
    ) async {
      statusCode = code;
      await pump(tester);
      await tester.tap(find.text('Envia l’enllaç'));
      await tester.pumpAndSettle();

      expect(find.text(message), findsOneWidget);
      expect(find.text('Mira el teu correu'), findsNothing);
      expect(find.text('Envia l’enllaç'), findsOneWidget);
    });
  }
}
