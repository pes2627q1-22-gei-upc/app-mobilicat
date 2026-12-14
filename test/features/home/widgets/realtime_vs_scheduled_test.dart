import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/departure_legend_storage.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/expected_delay_chip.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _scheduled = DateTime.now().add(const Duration(minutes: 10));

LineArrival _realtime() => LineArrival(
  line: 'L1',
  destination: 'Hospital de Bellvitge',
  scheduledTime: _scheduled,
  realtimeTime: _scheduled.add(const Duration(minutes: 3)),
  isRealtime: true,
);

LineArrival _scheduledOnly() =>
    LineArrival(line: 'L1', destination: 'Fondo', scheduledTime: _scheduled);

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
}

/// Color del text que conté [text].
Color? _colorOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.color;

void main() {
  group('Sortides en temps real vs teòriques', () {
    testWidgets('en temps real: minuts en verd i "En directe"', (tester) async {
      final arrival = _realtime();
      await _pump(tester, DepartureTimeInfo(arrival: arrival));

      final countdown = departureCountdownText(arrival).toLowerCase();
      expect(_colorOf(tester, countdown), departureLiveColor);
      expect(find.text('En directe'), findsOneWidget);
      expect(find.byIcon(Icons.sensors_rounded), findsOneWidget);
      expect(find.text('Horari previst'), findsNothing);
    });

    testWidgets('teòrica: minuts en gris i "Horari previst"', (tester) async {
      final arrival = _scheduledOnly();
      await _pump(tester, DepartureTimeInfo(arrival: arrival));

      final countdown = departureCountdownText(arrival).toLowerCase();
      expect(_colorOf(tester, countdown), departureScheduledColor);
      expect(find.text('Horari previst'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.text('En directe'), findsNothing);
    });

    test('el color dels minuts depèn de si és temps real', () {
      expect(departureCountdownColor(_realtime()), departureLiveColor);
      expect(
        departureCountdownColor(_scheduledOnly()),
        departureScheduledColor,
      );
    });

    testWidgets(
      'la fitxa de línia pinta el compte enrere amb el mateix color',
      (tester) async {
        final live = _realtime();
        final planned = _scheduledOnly();
        final stopsApiService = StopsApiService();

        await _pump(
          tester,
          LineDetailSheetContent(
            scrollController: ScrollController(),
            stop: const Stop(
              id: 's',
              name: 'Catalunya',
              latitude: 0,
              longitude: 0,
            ),
            lineName: 'L1',
            lineColor: Colors.red,
            isBus: false,
            lineArrivals: [live, planned],
            linePunctuality: const LinePunctuality(line: 'L1', days: []),
            initialDirections: const <LineDirection>[],
            stopsApiService: stopsApiService,
            onBackPressed: () {},
          ),
        );
        await tester.pump();

        expect(
          _colorOf(tester, departureCountdownText(live)),
          departureLiveColor,
        );
        expect(
          _colorOf(tester, departureCountdownText(planned)),
          departureScheduledColor,
        );

        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        stopsApiService.dispose();
      },
    );
  });

  group('Retard previst (US #33)', () {
    LineArrival fromApi({required bool realtime, String? status}) =>
        LineArrival.fromJson({
          'routeId': 'l1',
          'headsign': 'Fondo',
          'scheduledDeparture': _scheduled.toUtc().toIso8601String(),
          'realtimeDeparture': realtime
              ? _scheduled.toUtc().toIso8601String()
              : null,
          'timeSource': realtime ? 'REALTIME' : 'SCHEDULED',
          'status': status ?? 'SCHEDULED',
          'expectedDelay': {'seconds': 180, 'sampleSize': 30, 'basis': 'TIME'},
        });

    testWidgets('surt si no hi ha temps real, i l’hora no canvia', (
      tester,
    ) async {
      final arrival = fromApi(realtime: false).copyWith(line: 'L1');
      await _pump(tester, DepartureTimeInfo(arrival: arrival));
      expect(find.text('Retard previst: ~3 min'), findsOneWidget);
      expect(find.text(formatDepartureTime(_scheduled)), findsOneWidget);
    });

    for (final (name, arrival) in [
      ('amb temps real', fromApi(realtime: true)),
      ('cancel·lada', fromApi(realtime: false, status: 'CANCELLED')),
      ('sense prou dades', _scheduledOnly()),
    ]) {
      testWidgets('$name, no surt', (tester) async {
        await _pump(tester, DepartureTimeInfo(arrival: arrival));
        expect(find.byType(ExpectedDelayChip), findsNothing);
      });
    }
  });

  group('Llegenda', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    testWidgets('es mostra el primer cop i "Entesos" l’amaga', (tester) async {
      await _pump(tester, const DepartureLegendGate());
      await tester.pumpAndSettle();

      expect(find.text('Com llegir les hores'), findsOneWidget);
      expect(find.text('En directe'), findsOneWidget);
      expect(find.text('Horari previst'), findsOneWidget);

      await tester.tap(find.text('Entesos'));
      await tester.pumpAndSettle();

      expect(find.text('Com llegir les hores'), findsNothing);
      expect(await DepartureLegendStorage().isDismissed(), isTrue);
    });

    testWidgets('un cop vista, ja no es torna a mostrar', (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'departures_legend_dismissed': 'true',
      });

      await _pump(tester, const DepartureLegendGate());
      await tester.pumpAndSettle();

      expect(find.text('Com llegir les hores'), findsNothing);
    });
  });
}
