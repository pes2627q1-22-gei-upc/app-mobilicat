import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/features/admin/admin_route.dart';
import 'package:app_mobilicat/features/admin/view/admin_gate.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_shell.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/fake_admin_backend.dart';

/// Accés restringit al panell i ruta `/admin` (#287).
void main() {
  late FakeAdminBackend backend;
  late SessionService session;

  Future<void> pumpGate(
    WidgetTester tester, {
    String role = 'ADMIN',
    bool signedIn = true,
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    backend = FakeAdminBackend(role: role);
    session = (await tester.runAsync(() => testSession(signedIn: signedIn)))!;
    final api = (await tester.runAsync(() => backend.api(session: session)))!;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateInitialRoutes: (_) => [
          MaterialPageRoute<void>(
            builder: (_) => AdminGate(api: api, session: session),
          ),
        ],
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          builder: (_) => Text('App ${settings.name}'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Inicia la sessió i espera que se'n comprovi el rol.
  Future<void> signIn(WidgetTester tester) async {
    await tester.runAsync(() async {
      await session.signIn(accessToken: fakeJwt('u1'), refreshToken: 'r');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
  }

  bool readPanelData() =>
      backend.requests.any((r) => r.url.path.startsWith('/admin'));

  group('accés', () {
    testWidgets('un administrador hi entra', (tester) async {
      await pumpGate(tester);
      expect(find.byType(AdminShell), findsOneWidget);
      expect(find.text('Marta Vila'), findsOneWidget);
    });

    testWidgets('un altre compte no veu res del panell', (tester) async {
      await pumpGate(tester, role: 'USER');
      expect(find.byType(AdminShell), findsNothing);
      expect(find.text('No hi tens accés'), findsOneWidget);
      expect(readPanelData(), isFalse);

      await tester.tap(find.text('Torna a l’app'));
      await tester.pumpAndSettle();
      expect(find.text('App /'), findsOneWidget);
    });

    testWidgets('sense sessió, demana iniciar-la', (tester) async {
      await pumpGate(tester, signedIn: false);
      expect(find.text('Inicia sessió'), findsOneWidget);
      expect(find.byType(AdminShell), findsNothing);
      expect(backend.requests, isEmpty);

      // En entrar-hi, es comprova el rol.
      await signIn(tester);
      expect(find.byType(AdminShell), findsOneWidget);
    });

    testWidgets('en tancar la sessió, el panell desapareix', (tester) async {
      await pumpGate(tester);
      await tester.runAsync(() => session.signOut());
      await tester.pumpAndSettle();
      expect(find.byType(AdminShell), findsNothing);
      expect(find.text('Panell d’administració'), findsOneWidget);
    });

    testWidgets('si no es pot comprovar, no s’obre i es pot repetir', (
      tester,
    ) async {
      await pumpGate(tester, signedIn: false);
      backend.responses['GET /me'] = 500;
      await signIn(tester);
      expect(find.byType(AdminShell), findsNothing);

      backend.responses.remove('GET /me');
      await tester.tap(find.text('Torna-ho a provar'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminShell), findsOneWidget);
    });
  });

  group('ruta /admin', () {
    setUp(() => debugAdminPanelAvailable = true);
    tearDown(() => debugAdminPanelAvailable = null);

    test('només és a la web', () {
      expect(adminRouteFor(const RouteSettings(name: '/admin')), isNotNull);
      expect(adminRouteFor(const RouteSettings(name: '/admin/')), isNotNull);
      expect(adminRouteFor(const RouteSettings(name: '/admin?x=1')), isNotNull);
      expect(adminRouteFor(const RouteSettings(name: '/')), isNull);
      expect(adminRouteFor(const RouteSettings(name: '/administra')), isNull);

      debugAdminPanelAvailable = false;
      expect(adminRouteFor(const RouteSettings(name: '/admin')), isNull);
    });

    for (final (path, gate, shell) in [
      ('/admin', findsOneWidget, findsNothing),
      ('/', findsNothing, findsOneWidget),
      ('/no-existeix', findsNothing, findsOneWidget),
    ]) {
      testWidgets('en obrir l’app a $path', (tester) async {
        tester.platformDispatcher.defaultRouteNameTestValue = path;
        addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
        await tester.pumpWidget(const MobiliCatApp());
        await tester.pump(const Duration(milliseconds: 500));

        // Amb /admin, el mapa no s'arriba a carregar a sota.
        expect(find.byType(AdminGate, skipOffstage: false), gate);
        expect(find.byType(AppShell, skipOffstage: false), shell);
      });
    }
  });
}
