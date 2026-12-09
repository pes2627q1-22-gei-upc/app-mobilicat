import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/viewmodel/departure_advice_controller.dart';
import 'package:app_mobilicat/features/home/widgets/departure_advice_card.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../viewmodel/departure_advice_fakes.dart';

void main() {
  const origin = LatLng(41.38, 2.17);
  const homePlace = FrequentPlace(
    id: 'h',
    label: 'Casa',
    type: FrequentPlaceType.home,
    location: LatLng(41.45, 2.20),
  );
  const workPlace = FrequentPlace(
    id: 'w',
    label: 'Feina',
    type: FrequentPlaceType.work,
    location: LatLng(41.40, 2.19),
  );

  late FakeClock clock;
  late FakeItinerariesApi api;
  late DepartureAdviceController controller;

  setUp(() {
    clock = FakeClock(DateTime(2026, 12, 9, 8));
    api = FakeItinerariesApi();
    controller = DepartureAdviceController(api: api, now: clock.call);
  });

  DateTime at(Duration d) => clock.value.add(d);

  Future<void> show(
    WidgetTester tester, {
    List<FrequentPlace> places = const [homePlace, workPlace],
    ValueChanged<DepartureAdvice>? onSetReminder,
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: DepartureAdviceCard(
              controller: controller,
              origin: origin,
              places: places,
              onSetReminder: onSetReminder,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    // Desmunta la targeta (cancel·la el temporitzador) abans de destruir-ho.
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  }

  Color countdownColor(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('departure-countdown')))
      .style!
      .color!;

  testWidgets('mostra línia, parada, hora del vehicle i quant queda', (
    tester,
  ) async {
    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 12)),
        walk: const Duration(minutes: 5),
      ),
    ];
    await show(tester);

    expect(find.text('Surt en 12 min'), findsOneWidget);
    expect(find.text('L3'), findsOneWidget);
    expect(find.text('Parada: Diagonal'), findsOneWidget);
    expect(find.text('Metro surt a les 08:17'), findsOneWidget);
    expect(find.text('12:00'), findsOneWidget);
    expect(find.text('Cap a Feina'), findsOneWidget);
    expect(countdownColor(tester), ThemeData().colorScheme.primary);
    await close(tester);
  });

  testWidgets('el compte enrere avança amb el rellotge', (tester) async {
    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 12)),
        walk: const Duration(minutes: 5),
      ),
    ];
    await show(tester);
    expect(find.text('12:00'), findsOneWidget);

    clock.advance(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('11:30'), findsOneWidget);
    expect(find.text('Surt en 12 min'), findsOneWidget);
    await close(tester);
  });

  testWidgets('canvia de color a ambre quan queda poc i diu "Surt ara"', (
    tester,
  ) async {
    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 6)),
        walk: const Duration(minutes: 5),
      ),
    ];
    await show(tester);
    final calm = countdownColor(tester);

    clock.advance(const Duration(minutes: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Surt en 4 min'), findsOneWidget);
    final warning = countdownColor(tester);
    expect(warning, Colors.orange.shade800);
    expect(warning, isNot(calm));

    clock.advance(const Duration(minutes: 3, seconds: 30));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Surt ara'), findsOneWidget);
    expect(countdownColor(tester), Colors.orange.shade800);
    await close(tester);
  });

  testWidgets('en mode fosc l’ambre és més clar', (tester) async {
    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 3)),
        walk: const Duration(minutes: 5),
      ),
    ];
    await show(tester, theme: ThemeData.dark());

    expect(countdownColor(tester), Colors.amber.shade300);
    await close(tester);
  });

  testWidgets('si es perd la sortida, passa a la següent', (tester) async {
    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 2)),
        walk: const Duration(minutes: 5),
        line: 'A',
      ),
      departureItinerary(
        leaveAt: at(const Duration(minutes: 20)),
        walk: const Duration(minutes: 5),
        line: 'B',
      ),
    ];
    await show(tester);
    expect(find.text('A'), findsOneWidget);

    clock.advance(const Duration(minutes: 4));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('Surt en 16 min'), findsOneWidget);
    expect(
      find.text('Has perdut la sortida anterior. Et mostrem la següent.'),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('sense més sortides: "Ja no hi arribes" i es pot recalcular', (
    tester,
  ) async {
    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 2)),
        walk: const Duration(minutes: 5),
      ),
    ];
    await show(tester);

    clock.advance(const Duration(minutes: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ja no hi arribes'), findsOneWidget);
    expect(
      find.text('Cap altra sortida disponible ara mateix.'),
      findsOneWidget,
    );

    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 7)),
        walk: const Duration(minutes: 5),
      ),
    ];
    final callsBefore = api.calls;
    await tester.tap(find.text('Tornar a calcular'));
    await tester.pump();
    await tester.pump();

    expect(api.calls, callsBefore + 1);
    expect(find.text('Surt en 7 min'), findsOneWidget);
    await close(tester);
  });

  testWidgets('un error de l’API es mostra amb el seu missatge', (
    tester,
  ) async {
    api.error = const ItinerariesException(ItinerariesErrorKind.connection);
    await show(tester);

    expect(
      find.text('No s’ha pogut connectar amb el servidor.'),
      findsOneWidget,
    );
    expect(find.text('Tornar a calcular'), findsOneWidget);
    await close(tester);
  });

  testWidgets('per defecte la destinació és la feina i es pot canviar', (
    tester,
  ) async {
    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 12)),
        walk: const Duration(minutes: 5),
      ),
    ];
    await show(tester);
    expect(api.lastDestination, workPlace.location);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Casa'));
    await tester.pump();
    await tester.pump();

    expect(api.lastDestination, homePlace.location);
    expect(find.text('Cap a Casa'), findsOneWidget);
    await close(tester);
  });

  testWidgets('sense feina, agafa el primer lloc', (tester) async {
    await show(tester, places: const [homePlace]);

    expect(api.lastDestination, homePlace.location);
    expect(find.byType(ChoiceChip), findsNothing);
    await close(tester);
  });

  testWidgets('el botó d’avís només hi és amb onSetReminder', (tester) async {
    api.result = [
      departureItinerary(
        leaveAt: at(const Duration(minutes: 12)),
        walk: const Duration(minutes: 5),
      ),
    ];
    await show(tester);
    expect(find.text('Avisa’m abans de sortir'), findsNothing);
    await close(tester);

    controller = DepartureAdviceController(api: api, now: clock.call);
    DepartureAdvice? requested;
    await show(tester, onSetReminder: (advice) => requested = advice);
    await tester.tap(find.text('Avisa’m abans de sortir'));

    expect(requested, isNotNull);
    expect(requested!.leaveAt, at(const Duration(minutes: 12)));
    await close(tester);
  });
}
