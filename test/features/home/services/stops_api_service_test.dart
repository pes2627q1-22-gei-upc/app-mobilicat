import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _scheduled = DateTime.now().add(const Duration(minutes: 10));

LineArrival _arrival({
  Duration? delay,
  DepartureStatus status = DepartureStatus.scheduled,
}) => LineArrival(
  line: 'L12',
  destination: 'Reina Elisenda',
  scheduledTime: _scheduled,
  realtimeTime: delay == null ? null : _scheduled.add(delay),
  isRealtime: delay != null,
  status: status,
);

Future<void> _pumpInfo(WidgetTester tester, LineArrival arrival) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: DepartureTimeInfo(arrival: arrival)),
    ),
  );
}

void main() {
  group('DepartureTimeInfo', () {
    testWidgets('amb retard ratlla l’hora teòrica i mostra el retard', (
      tester,
    ) async {
      await _pumpInfo(tester, _arrival(delay: const Duration(minutes: 3)));

      final theoretical = tester.widget<Text>(
        find.text(formatDepartureTime(_scheduled)),
      );
      expect(theoretical.style?.decoration, TextDecoration.lineThrough);
      expect(
        find.text(
          formatDepartureTime(_scheduled.add(const Duration(minutes: 3))),
        ),
        findsOneWidget,
      );
      expect(find.text('+3 min'), findsOneWidget);
    });

    testWidgets('en temps real i a l’hora mostra "Puntual"', (tester) async {
      await _pumpInfo(tester, _arrival(delay: Duration.zero));

      expect(find.text('Puntual'), findsOneWidget);
      // Sense diferència no hi ha cap hora ratllada.
      expect(find.text(formatDepartureTime(_scheduled)), findsOneWidget);
    });

    testWidgets('sense temps real indica que és l’horari previst', (
      tester,
    ) async {
      await _pumpInfo(tester, _arrival());

      expect(find.text('Horari previst'), findsOneWidget);
    });

    testWidgets('mostra les sortides cancel·lades', (tester) async {
      await _pumpInfo(tester, _arrival(status: DepartureStatus.cancelled));

      expect(find.text('Cancel·lat'), findsOneWidget);
    });
  });

  testWidgets(
    'la fitxa de línia refresca les sortides cada 30 s i para en tancar-la',
    (tester) async {
      var loads = 0;
      const stop = Stop(
        id: 's',
        name: 'Reina Elisenda',
        latitude: 0,
        longitude: 0,
      );

      final stopsApiService = StopsApiService();

      Widget sheet() => MaterialApp(
        home: Scaffold(
          body: LineDetailSheetContent(
            scrollController: ScrollController(),
            stop: stop,
            lineName: 'L12',
            lineColor: Colors.purple,
            isBus: false,
            lineArrivals: const [],
            linePunctuality: const LinePunctuality(line: 'L12', days: []),
            initialDirections: const <LineDirection>[],
            stopsApiService: stopsApiService,
            onBackPressed: () {},
            loadArrivals: () async {
              loads++;
              return [_arrival(delay: const Duration(minutes: 2))];
            },
          ),
        ),
      );

      await tester.pumpWidget(sheet());
      await tester.pump();

      // En obrir-la ja demana dades reals.
      expect(loads, 1);
      expect(find.text('+2 min'), findsOneWidget);

      await tester.pump(const Duration(seconds: 30));
      expect(loads, 2);

      // En tancar-la, el temporitzador s'atura.
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(seconds: 90));
      expect(loads, 2);

      stopsApiService.dispose();
    },
  );
}
