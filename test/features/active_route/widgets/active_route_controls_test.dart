import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/active_route/widgets/active_route_controls.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/sample_itinerary.dart';
import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/active_route_fixture.dart';

/// Iniciar i finalitzar el trajecte al detall de l'itinerari (#314).
void main() {
  late FakeActiveRouteBackend backend;
  var signInAsked = 0;

  Future<void> pump(
    WidgetTester tester,
    Itinerary itinerary, {
    bool signedIn = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    signInAsked = 0;
    final session = await testSession(signedIn: signedIn);
    SessionService.instance = session;
    backend = FakeActiveRouteBackend();
    final store = ActiveRouteStore.instance = backend.store(session);
    addTearDown(() {
      store.dispose();
      ActiveRouteStore.instance = ActiveRouteStore();
      SessionService.instance = SessionService();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActiveRouteControls(
            itinerary: itinerary,
            askToSignIn: () async => signInAsked++,
            onOpen: (_) {},
          ),
        ),
      ),
    );
  }

  testWidgets('inicia i finalitza', (tester) async {
    await pump(tester, l3AndL5());
    await tester.tap(find.text('Iniciar trajecte'));
    await tester.pumpAndSettle();
    expect(backend.calls, ['PUT']);
    expect(find.textContaining('Trajecte iniciat'), findsOneWidget);

    await tester.tap(find.text('Finalitzar trajecte'));
    await tester.pumpAndSettle();
    expect(backend.calls, ['PUT', 'DELETE']);
    expect(find.text('Iniciar trajecte'), findsOneWidget);
  });

  testWidgets('demana confirmació si ja n’hi ha un altre', (tester) async {
    await pump(tester, l3AndL5());
    await ActiveRouteStore.instance.start(l3AndL5(line: 'L1'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Iniciar trajecte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel·la'));
    await tester.pumpAndSettle();
    expect(backend.calls, ['PUT']);

    await tester.tap(find.text('Iniciar trajecte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canvia'));
    await tester.pumpAndSettle();
    expect(backend.calls, ['PUT', 'PUT']);
    expect(find.text('Finalitzar trajecte'), findsOneWidget);
    await ActiveRouteStore.instance.finish();
  });

  testWidgets('si el servidor falla, ho diu i es pot tornar a provar', (
    tester,
  ) async {
    await pump(tester, l3AndL5());
    backend.status = 500;
    await tester.tap(find.text('Iniciar trajecte'));
    await tester.pumpAndSettle();
    expect(find.text('El servidor no respon ara mateix.'), findsOneWidget);
    expect(find.text('Iniciar trajecte'), findsOneWidget);
  });

  testWidgets('sense sessió demana iniciar-la', (tester) async {
    await pump(tester, l3AndL5(), signedIn: false);
    await tester.tap(find.text('Iniciar trajecte'));
    await tester.pumpAndSettle();
    expect(signInAsked, 1);
    expect(backend.calls, isEmpty);
  });

  testWidgets('no surt si ja ha passat o no es pot seguir', (tester) async {
    await pump(tester, l3AndL5(inMinutes: -60));
    expect(find.text('Iniciar trajecte'), findsNothing);
    await pump(
      tester,
      sampleItinerary(DateTime.now().add(const Duration(days: 1))),
    );
    expect(find.text('Iniciar trajecte'), findsNothing);
  });
}
