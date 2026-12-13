import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/view/forgot_password_screen.dart';
import 'package:app_mobilicat/features/auth/view/google_sign_in_flow.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/auth/view/set_password_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _password = 'contrasenya nova';

Future<void> _fill(
  WidgetTester tester, {
  String password = _password,
  String confirmation = _password,
}) async {
  await tester.enterText(find.byType(TextFormField).first, password);
  await tester.enterText(find.byType(TextFormField).last, confirmation);
  await tester.tap(find.text('Desa la contrasenya'));
  await tester.pumpAndSettle();
}

void main() {
  late SessionService session;
  late List<http.Request> requests;

  /// Servei sense sessió iniciada, amb un backend simulat.
  Future<AuthApiService> service(
    http.Response Function(http.Request request) respond,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    requests = [];
    final client = MockClient((request) async {
      requests.add(request);
      return respond(request);
    });
    session = SessionService(client: client);
    await session.restore();
    return AuthApiService(client: client, session: session);
  }

  group('des de l’enllaç del correu', () {
    testWidgets('canvia la contrasenya i porta a iniciar sessió', (
      tester,
    ) async {
      final api = await service((_) => http.Response('', 204));
      await tester.pumpWidget(
        MaterialApp(
          home: SetPasswordScreen.reset(token: 'a.b.c', service: api),
        ),
      );
      expect(find.text('Tria una contrasenya nova'), findsOneWidget);

      await _fill(tester);

      expect(requests.single.url.path, '/auth/password/reset');
      expect(jsonDecode(requests.single.body), {
        'token': 'a.b.c',
        'password': _password,
      });
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.text('Contrasenya canviada. Ja pots iniciar sessió.'),
        findsOneWidget,
      );
      expect(session.isSignedIn, isFalse);
    });

    testWidgets('no envia res si no és vàlida o no coincideix', (tester) async {
      final api = await service((_) => http.Response('', 204));
      await tester.pumpWidget(
        MaterialApp(
          home: SetPasswordScreen.reset(token: 'a.b.c', service: api),
        ),
      );

      await _fill(tester, password: 'curta', confirmation: 'curta');
      expect(
        find.text('La contrasenya ha de tenir mínim 8 caràcters'),
        findsOneWidget,
      );

      await _fill(tester, confirmation: 'una altra cosa');
      expect(find.text('Les contrasenyes no coincideixen'), findsOneWidget);
      expect(requests, isEmpty);
    });

    testWidgets('si l’enllaç ha caducat, en deixa demanar un altre', (
      tester,
    ) async {
      final api = await service((_) => http.Response('{}', 401));
      await tester.pumpWidget(
        MaterialApp(
          home: SetPasswordScreen.reset(token: 'a.b.c', service: api),
        ),
      );

      await _fill(tester);
      expect(find.text('Aquest enllaç ja no serveix'), findsOneWidget);

      await tester.tap(find.text('Demana un altre enllaç'));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    });

    testWidgets('un enllaç sense token tampoc no serveix', (tester) async {
      final api = await service((_) => http.Response('', 204));
      await tester.pumpWidget(
        MaterialApp(
          home: SetPasswordScreen.reset(token: '', service: api),
        ),
      );

      expect(find.text('Aquest enllaç ja no serveix'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
    });
  });

  group('en entrar amb Google', () {
    /// Obre el flux de Google i retorna on quedarà si l'usuari ha entrat.
    Future<List<bool>> start(WidgetTester tester, AuthApiService api) async {
      final results = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  results.add(await signInWithGoogle(context, api, 'a.b.c')),
              child: const Text('Google'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Google'));
      await tester.pumpAndSettle();
      return results;
    }

    http.Response google({required bool? hasPassword}) => http.Response(
      jsonEncode({
        'accessToken': 'a1',
        'refreshToken': 'r1',
        'hasPassword': ?hasPassword,
      }),
      200,
    );

    testWidgets('un compte sense contrasenya l’ha de crear per entrar', (
      tester,
    ) async {
      final api = await service(
        (request) => request.url.path == '/auth/google'
            ? google(hasPassword: false)
            : http.Response('', 204),
      );
      final results = await start(tester, api);

      expect(find.text('Crea una contrasenya'), findsOneWidget);
      expect(session.isSignedIn, isFalse);

      await _fill(tester);

      expect(requests.last.url.path, '/auth/password');
      expect(requests.last.headers['Authorization'], 'Bearer a1');
      expect(jsonDecode(requests.last.body), {'password': _password});
      expect(results, [true]);
      expect(session.isSignedIn, isTrue);
      expect(await session.accessToken, 'a1');
    });

    testWidgets('si torna enrere sense crear-la, no ha entrat', (tester) async {
      final api = await service((_) => google(hasPassword: false));
      final results = await start(tester, api);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(results, [false]);
      expect(session.isSignedIn, isFalse);
    });

    testWidgets('si no es pot desar, ho diu i no tanca la pantalla', (
      tester,
    ) async {
      final api = await service(
        (request) => request.url.path == '/auth/google'
            ? google(hasPassword: false)
            : http.Response('', 500),
      );
      final results = await start(tester, api);

      await _fill(tester);

      expect(find.text('No s’ha pogut desar la contrasenya.'), findsOneWidget);
      expect(results, isEmpty);
      expect(session.isSignedIn, isFalse);
    });

    // Sense el camp: un backend anterior a aquesta funció
    for (final hasPassword in [true, null]) {
      testWidgets('amb hasPassword $hasPassword entra directament', (
        tester,
      ) async {
        final api = await service((_) => google(hasPassword: hasPassword));
        final results = await start(tester, api);

        expect(find.byType(SetPasswordScreen), findsNothing);
        expect(results, [true]);
        expect(session.isSignedIn, isTrue);
      });
    }
  });
}
