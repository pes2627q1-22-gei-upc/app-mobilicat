import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/vehicle_details_card.dart';
import 'package:app_mobilicat/features/home/widgets/vehicles_layer.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/services/occupancy_api_service.dart';
import 'package:app_mobilicat/features/occupancy/viewmodel/occupancy_store.dart';
import 'package:app_mobilicat/features/occupancy/widgets/occupancy_chip.dart';
import 'package:app_mobilicat/features/occupancy/widgets/occupancy_report_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../routes/fixtures/session_fixture.dart';

class _FakeService implements OccupancyApiService {
  OccupancyException? error;
  final reports = <OccupancyReport>[];

  @override
  Future<OccupancyEstimate?> report(OccupancyReport report) async {
    reports.add(report);
    if (error != null) throw error!;
    return null;
  }

  @override
  void dispose() {}
}

LineArrival _departure(String line, String destination, String journeyId) {
  return LineArrival(
    line: line,
    destination: destination,
    routeId: 'r-$line',
    journeyId: journeyId,
    scheduledTime: DateTime.now().add(const Duration(minutes: 8)),
  );
}

OccupancyEstimate _estimate(OccupancyLevel level, {int reports = 3}) =>
    OccupancyEstimate(
      level: level,
      reportCount: reports,
      updatedAt: DateTime.now(),
    );

void main() {
  late _FakeService service;

  Future<OccupancyStore> store({bool signedIn = true}) async {
    service = _FakeService();
    return OccupancyStore(
      service: service,
      session: await testSession(signedIn: signedIn),
    );
  }

  /// Pantalla amb un botó que comença el flux d'informar.
  Future<void> pumpStarter(
    WidgetTester tester,
    OccupancyStore occupancy, {
    List<LineArrival> departures = const [],
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => startOccupancyReport(
                context,
                subtitle: 'Línia V15',
                departures: departures,
                store: occupancy,
                buildReport: (level, departure) => OccupancyReport(
                  agencyId: 'tmb',
                  routeId: departure?.routeId ?? 'r-v15',
                  journeyId: departure?.journeyId ?? 'j-vehicle',
                  level: level,
                ),
              ),
              child: const Text('informar'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('informar'));
    await tester.pumpAndSettle();
  }

  group('flux per informar de l’ocupació', () {
    testWidgets('des del vehicle: tria el nivell i l’envia', (tester) async {
      final occupancy = await store();
      await pumpStarter(tester, occupancy);

      expect(find.text('Com va de ple?'), findsOneWidget);
      expect(find.text('Línia V15'), findsOneWidget);
      for (final level in OccupancyLevel.values) {
        expect(
          find.byKey(OccupancyReportSheet.levelKey(level)),
          findsOneWidget,
        );
      }

      await tester.tap(
        find.byKey(OccupancyReportSheet.levelKey(OccupancyLevel.full)),
      );
      await tester.pumpAndSettle();

      expect(service.reports.single.level, OccupancyLevel.full);
      expect(service.reports.single.journeyId, 'j-vehicle');
      expect(find.text('Com va de ple?'), findsNothing);
      expect(find.text('Gràcies per informar de l’ocupació!'), findsOneWidget);
      expect(occupancy.resolve('j-vehicle', null)?.level, OccupancyLevel.full);
    });

    testWidgets('des de la parada: primer tria la sortida', (tester) async {
      final occupancy = await store();
      await pumpStarter(
        tester,
        occupancy,
        departures: [
          _departure('V15', 'Barceloneta', 'j-1'),
          _departure('H12', 'Gornal', 'j-2'),
        ],
      );

      expect(find.text('Quin vehicle?'), findsOneWidget);
      expect(find.text('Barceloneta'), findsOneWidget);
      expect(find.text('Gornal'), findsOneWidget);

      await tester.tap(find.byKey(OccupancyReportSheet.departureKey(1)));
      await tester.pumpAndSettle();

      expect(find.text('Com va de ple?'), findsOneWidget);
      expect(find.text('H12 → Gornal'), findsOneWidget);

      await tester.tap(
        find.byKey(OccupancyReportSheet.levelKey(OccupancyLevel.empty)),
      );
      await tester.pumpAndSettle();

      final report = service.reports.single;
      expect(report.journeyId, 'j-2');
      expect(report.routeId, 'r-H12');
      expect(report.level, OccupancyLevel.empty);
    });

    testWidgets('des de la parada es pot tornar a la llista', (tester) async {
      final occupancy = await store();
      await pumpStarter(
        tester,
        occupancy,
        departures: [_departure('V15', 'Barceloneta', 'j-1')],
      );

      await tester.tap(find.byKey(OccupancyReportSheet.departureKey(0)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Enrere'));
      await tester.pumpAndSettle();

      expect(find.text('Quin vehicle?'), findsOneWidget);
    });

    testWidgets('si el backend encara no hi és, ho diu i no tanca', (
      tester,
    ) async {
      final occupancy = await store();
      service.error = const OccupancyException(OccupancyErrorKind.notAvailable);
      await pumpStarter(tester, occupancy);

      await tester.tap(
        find.byKey(OccupancyReportSheet.levelKey(OccupancyLevel.moderate)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Informar de l’ocupació encara no està disponible.'),
        findsOneWidget,
      );
      expect(find.text('Com va de ple?'), findsOneWidget);
      expect(occupancy.resolve('j-vehicle', null), isNull);
    });

    testWidgets('sense sessió demana iniciar-la', (tester) async {
      final occupancy = await store(signedIn: false);
      await pumpStarter(tester, occupancy);

      expect(
        find.text('Inicia sessió per informar de l’ocupació'),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancel·la'));
      await tester.pumpAndSettle();

      expect(find.text('Com va de ple?'), findsNothing);
      expect(service.reports, isEmpty);
    });
  });

  test('només es pot informar de sortides que circulen amb viatge', () {
    final ok = _departure('V15', 'Barceloneta', 'j-1');
    const noJourney = LineArrival(
      line: 'V15',
      destination: 'Barceloneta',
      routeId: 'r-V15',
    );
    final cancelled = LineArrival(
      line: 'V15',
      destination: 'Barceloneta',
      routeId: 'r-V15',
      journeyId: 'j-3',
      status: DepartureStatus.cancelled,
      scheduledTime: DateTime.now(),
    );

    expect(reportableDepartures([ok, noJourney, cancelled]), [ok]);
  });

  group('mostrar l’ocupació', () {
    Widget card({
      OccupancyEstimate? occupancy,
      VoidCallback? onReportOccupancy,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: VehicleDetailsCard(
              vehicle: Vehicle(
                vehicleId: 'v1',
                agencyId: 'tmb',
                position: const LatLng(41.39, 2.17),
                updatedAt: DateTime.now(),
              ),
              isFollowing: false,
              isStale: false,
              onClose: () {},
              onToggleFollow: () {},
              occupancy: occupancy,
              onReportOccupancy: onReportOccupancy,
            ),
          ),
        ),
      );
    }

    testWidgets('fitxa del vehicle sense dades: ho diu i permet informar', (
      tester,
    ) async {
      var reports = 0;
      await tester.pumpWidget(card(onReportOccupancy: () => reports++));

      expect(find.text('Sense dades d’ocupació'), findsOneWidget);
      await tester.tap(find.byKey(VehicleDetailsCard.reportOccupancyKey));
      expect(reports, 1);
    });

    testWidgets('fitxa del vehicle amb dades: nivell i d’on surt', (
      tester,
    ) async {
      await tester.pumpWidget(card(occupancy: _estimate(OccupancyLevel.full)));

      expect(find.text('Ple'), findsOneWidget);
      expect(find.textContaining('Segons 3 usuaris'), findsOneWidget);
      // Sense línia no es pot informar.
      expect(find.byKey(VehicleDetailsCard.reportOccupancyKey), findsNothing);
    });

    testWidgets('el marcador del vehicle porta el punt d’ocupació', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(
            child: VehicleMarker(
              mode: VehicleMode.bus,
              occupancy: OccupancyLevel.moderate,
            ),
          ),
        ),
      );

      final dot = tester.widget<OccupancyDot>(find.byType(OccupancyDot));
      expect(dot.level, OccupancyLevel.moderate);
    });

    testWidgets('el marcador sense ocupació no en porta', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(child: VehicleMarker(mode: VehicleMode.bus)),
        ),
      );

      expect(find.byType(OccupancyDot), findsNothing);
    });

    testWidgets('les pròximes sortides mostren l’ocupació', (tester) async {
      final occupancy = await store();
      final departure = LineArrival(
        line: 'V15',
        destination: 'Barceloneta',
        journeyId: 'j-1',
        scheduledTime: DateTime.now().add(const Duration(minutes: 5)),
        occupancy: _estimate(OccupancyLevel.empty),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DepartureTimeInfo(arrival: departure, store: occupancy),
          ),
        ),
      );

      expect(find.text('Buit'), findsOneWidget);
    });

    testWidgets('una sortida mostra a l’acte el que ha informat l’usuari', (
      tester,
    ) async {
      final occupancy = await store();
      final departure = LineArrival(
        line: 'V15',
        destination: 'Barceloneta',
        routeId: 'r-V15',
        journeyId: 'j-1',
        scheduledTime: DateTime.now().add(const Duration(minutes: 5)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DepartureTimeInfo(arrival: departure, store: occupancy),
          ),
        ),
      );
      expect(find.byType(OccupancyChip), findsNothing);

      await occupancy.report(
        const OccupancyReport(
          agencyId: 'tmb',
          routeId: 'r-V15',
          journeyId: 'j-1',
          level: OccupancyLevel.full,
        ),
      );
      await tester.pump();

      expect(find.text('Ple'), findsOneWidget);
    });
  });
}
