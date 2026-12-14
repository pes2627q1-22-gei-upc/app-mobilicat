import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_store.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/scheduled_trips_screen.dart';
import 'package:app_mobilicat/features/routes/widgets/scheduled_trip_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/favourite_route_fixture.dart';
import '../fixtures/sample_itinerary.dart';
import '../fixtures/session_fixture.dart';

class _MemoryStore implements ScheduledTripsStore {
  final data = <String, List<ScheduledTrip>>{};

  @override
  Future<List<ScheduledTrip>> load(String userId) async =>
      List.of(data[userId] ?? const []);

  @override
  Future<void> save(String userId, List<ScheduledTrip> trips) async =>
      data[userId] = List.of(trips);
}

final DateTime _day = DateTime(2026, 11, 18);
late ScheduledTripsService _service;
late _MemoryStore _store;

Future<void> _pump(WidgetTester tester, {bool signedIn = true}) async {
  tester.view.physicalSize = const Size(1500, 6000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});

  final session = await tester.runAsync(() => testSession(signedIn: signedIn));
  SessionService.instance = session!;
  _store = _MemoryStore();
  _service = ScheduledTripsService(session: session, store: _store);
  await _service.init();
  addTearDown(_service.dispose);

  await tester.pumpWidget(
    MaterialApp(
      home: RouteDetailScreen(
        itinerary: sampleItinerary(_day),
        favouriteRoutesService: FakeFavouriteRoutesService(),
        scheduledTrips: _service,
        showMapTiles: false,
        userIncidents: const [],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('«Programa aquest trajecte» obre el full prellenat', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tap(find.byTooltip('Programa aquest trajecte'));
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(TextField, 'Basílica de la Sagrada Família'),
      findsOneWidget,
    );
    expect(find.text('Carrer de Balmes, 12'), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(ScheduledTripSheet),
        matching: find.text('09:00'),
      ),
      findsOneWidget,
    );
    expect(find.text('18/11/2026'), findsOneWidget);
    final modes = tester.widget<SegmentedButton<ScheduledTripTimeMode>>(
      find.byType(SegmentedButton<ScheduledTripTimeMode>),
    );
    expect(modes.selected, {ScheduledTripTimeMode.departAt});
    expect(find.text('Afegeix a Google Calendar'), findsNothing);
  });

  testWidgets('desar-lo l’afegeix amb la durada i es pot veure al calendari', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Programa aquest trajecte'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();

    final trip = _service.trips.single;
    expect(trip.name, 'Basílica de la Sagrada Família');
    expect(trip.origin.name, 'Carrer de Balmes, 12');
    expect(trip.origin.point, isNotNull);
    expect(trip.destination.point, isNotNull);
    expect(trip.timeMode, ScheduledTripTimeMode.departAt);
    expect(trip.minuteOfDay, 9 * 60);
    expect(trip.startDate, _day);
    expect(trip.durationMinutes, 26);
    expect(trip.favouriteRouteId, isNull);
    expect(_store.data['u1'], hasLength(1));
    expect(find.text('Trajecte programat'), findsOneWidget);

    await tester.tap(find.text('Veure'));
    await tester.pumpAndSettle();
    expect(find.byType(ScheduledTripsScreen), findsOneWidget);
  });

  testWidgets('cancel·lar el full no afegeix res', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Programa aquest trajecte'));
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(_service.trips, isEmpty);
    expect(find.text('Trajecte programat'), findsNothing);
  });

  testWidgets('sense sessió demana iniciar-la', (tester) async {
    await _pump(tester, signedIn: false);

    await tester.tap(find.byTooltip('Programa aquest trajecte'));
    await tester.pumpAndSettle();

    expect(find.text('Inicia sessió per programar trajectes'), findsOneWidget);
    expect(_service.trips, isEmpty);
  });
}
