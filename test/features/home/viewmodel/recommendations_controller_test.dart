import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/viewmodel/recommendations_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/recommendations_fakes.dart';
import '../widgets/recommendation_samples.dart';
import 'departure_advice_fakes.dart';

/// Recomanacions de la pantalla principal (US #30, #335).
void main() {
  late SessionService session;
  late FakeRecommendationsApi api;
  late FakeSettings settings;
  late FakeClock clock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    session = await testSession();
    api = FakeRecommendationsApi()..result = [sampleRecommendation()];
    settings = FakeSettings();
    clock = FakeClock(sampleNow);
  });

  RecommendationsController create({SessionService? withSession}) {
    final controller = RecommendationsController(
      api: api,
      session: withSession ?? session,
      settings: settings,
      now: clock.call,
      dismissals: MemoryDismissals(),
      scheduledTrips: emptyTrips(withSession ?? session),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  test('carrega i mostra la primera recomanació', () async {
    api.result = [
      sampleRecommendation(id: 'a'),
      sampleRecommendation(id: 'b', destination: 'Biblioteca'),
    ];
    final controller = create()
      ..start()
      ..setVisible(visible: true);
    await pumpEventQueue();

    expect(api.calls, 1);
    expect(controller.current!.id, 'a');
  });

  test('amb l’opció desactivada no en demana ni en mostra', () async {
    settings.setRecommendations(enabled: false);
    final controller = create()
      ..start()
      ..setVisible(visible: true);
    await pumpEventQueue();

    expect(api.calls, 0);
    expect(controller.current, isNull);

    await controller.refresh();
    expect(api.calls, 0);
    expect(controller.current, isNull);
  });

  test(
    'en desactivar l’opció les esborra i en reactivar-la en demana',
    () async {
      final controller = create()
        ..start()
        ..setVisible(visible: true);
      await pumpEventQueue();
      expect(controller.current, isNotNull);

      settings.setRecommendations(enabled: false);
      expect(controller.current, isNull);

      settings.setRecommendations(enabled: true);
      await pumpEventQueue();
      expect(api.calls, 2);
      expect(controller.current, isNotNull);
    },
  );

  test('sense sessió no en demana ni en mostra', () async {
    final signedOut = await testSession(signedIn: false);
    final controller = create(withSession: signedOut)
      ..start()
      ..setVisible(visible: true);
    await pumpEventQueue();

    expect(api.calls, 0);
    expect(controller.current, isNull);
  });

  test(
    'en tancar la sessió s’esborren, i en iniciar-la es carreguen',
    () async {
      final controller = create()
        ..start()
        ..setVisible(visible: true);
      await pumpEventQueue();
      expect(controller.current, isNotNull);

      await session.signOut();
      expect(controller.current, isNull);

      await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'r');
      await pumpEventQueue();
      expect(api.calls, 2);
      expect(controller.current, isNotNull);
    },
  );

  test('descarta les que ja haurien d’haver sortit', () async {
    api.result = [
      sampleRecommendation(id: 'vella', leaveIn: const Duration(minutes: -30)),
      sampleRecommendation(id: 'nova', leaveIn: const Duration(minutes: 5)),
    ];
    final controller = create()
      ..start()
      ..setVisible(visible: true);
    await pumpEventQueue();
    expect(controller.current!.id, 'nova');

    // Passa l'hora de sortir (i el marge) mentre es mostra.
    clock.advance(const Duration(minutes: 20));
    expect(controller.current, isNull);
  });

  test('una sense proposta de sortida es mostra igualment', () async {
    api.result = [sampleRecommendation(withSuggestion: false)];
    final controller = create()
      ..start()
      ..setVisible(visible: true);
    await pumpEventQueue();
    expect(controller.current, isNotNull);
  });

  test(
    'una resposta que arriba tard, ja desactivada l’opció, s’ignora',
    () async {
      final gate = Completer<void>();
      api.gate = gate;
      final controller = create()
        ..start()
        ..setVisible(visible: true);
      await pumpEventQueue();
      expect(api.calls, 1);

      settings.setRecommendations(enabled: false);
      gate.complete();
      api.gate = null;
      await pumpEventQueue();
      settings.setRecommendations(enabled: true);

      // Abans que arribi la nova petició, no es veu res de l'antiga.
      expect(controller.current, isNull);
      await pumpEventQueue();
      expect(controller.current, isNotNull);
    },
  );

  testWidgets('es refresca cada 15 minuts mentre el mapa és visible', (
    tester,
  ) async {
    final controller = create()
      ..start()
      ..setVisible(visible: true);
    await tester.pump();
    expect(api.calls, 1);

    await tester.pump(const Duration(minutes: 14));
    expect(api.calls, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(api.calls, 2);
    await tester.pump(const Duration(minutes: 15));
    expect(api.calls, 3);

    // Amb el mapa amagat, es para.
    controller.setVisible(visible: false);
    await tester.pump(const Duration(minutes: 45));
    expect(api.calls, 3);

    // En tornar-hi, si fa massa que no s'ha demanat, es demana de seguida.
    clock.advance(const Duration(minutes: 45));
    controller.setVisible(visible: true);
    await tester.pump();
    expect(api.calls, 4);
    controller.setVisible(visible: false);
  });

  testWidgets('en tornar a l’app es torna a demanar', (tester) async {
    final controller = create()
      ..start()
      ..setVisible(visible: true);
    await tester.pump();
    expect(api.calls, 1);

    controller.onResume();
    await tester.pump();
    expect(api.calls, 2);

    // Amb el mapa amagat, no cal.
    controller
      ..setVisible(visible: false)
      ..onResume();
    await tester.pump();
    expect(api.calls, 2);
  });
}
