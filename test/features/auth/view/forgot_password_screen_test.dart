import 'dart:convert';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/view/forgot_password_screen.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<http.Request> requests;

  AuthApiService service(int statusCode) {
    requests = [];
    return AuthApiService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', statusCode);
      }),
    );
  }

  Future<void> send(WidgetTester tester, AuthApiService api) async {
    await tester.pumpWidget(
      MaterialApp(home: ForgotPasswordScreen(service: api)),
    );
    await tester.enterText(find.byType(TextFormField), ' anna@example.com ');
    await tester.tap(find.text('Envia l’enllaç'));
    await tester.pumpAndSettle();
  }

  testWidgets('demana l’enllaç, en l’idioma de l’app', (tester) async {
    AppLanguage.setForTesting('es');
    addTearDown(() => AppLanguage.setForTesting('ca'));
    final api = service(204);
    await tester.pumpWidget(
      MaterialApp(home: ForgotPasswordScreen(service: api)),
    );
    await tester.enterText(find.byType(TextFormField), ' anna@example.com ');
    await tester.tap(find.text('Enviar el enlace'));
    await tester.pumpAndSettle();

    expect(requests.single.url.path, '/auth/password/forgot');
    expect(jsonDecode(requests.single.body), {
      'email': 'anna@example.com',
      'language': 'es',
    });
    expect(find.text('Mira tu correo'), findsOneWidget);
  });

  testWidgets('no diu si el correu té compte', (tester) async {
    await send(tester, service(204));

    expect(find.text('Mira el teu correu'), findsOneWidget);
    expect(
      find.textContaining('Si anna@example.com té un compte'),
      findsOneWidget,
    );
  });

  testWidgets('avisa si s’ha demanat massa cops', (tester) async {
    await send(tester, service(429));

    expect(
      find.text('Ja has demanat un enllaç fa poc. Espera uns minuts.'),
      findsOneWidget,
    );
    expect(find.text('Mira el teu correu'), findsNothing);
  });

  testWidgets('avisa si el correu no s’ha pogut enviar', (tester) async {
    await send(tester, service(503));

    expect(find.text('No s’ha pogut enviar el correu.'), findsOneWidget);
  });

  group('des de l’inici de sessió', () {
    Future<String> openWith(WidgetTester tester, String identifier) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      await tester.enterText(find.byType(TextFormField).first, identifier);
      await tester.tap(find.text('Has oblidat la contrasenya?'));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      return tester
          .widget<TextFormField>(find.byType(TextFormField))
          .controller!
          .text;
    }

    testWidgets('porta el correu que s’havia escrit', (tester) async {
      expect(await openWith(tester, 'anna@example.com'), 'anna@example.com');
    });

    testWidgets('però no el nickname', (tester) async {
      expect(await openWith(tester, 'anna'), isEmpty);
    });
  });
}
